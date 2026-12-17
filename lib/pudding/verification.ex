defmodule Pudding.Verification do
  @moduledoc """
  Runs the same standalone Lynx program as the direct baseline in a fresh VM.
  Checks elaborated theorem types using Lean's own expression equality and
  binds predicate definitions separately. Only locally produced compiled Lean
  modules are imported. No compiled module from a received bundle is loaded.
  """
  alias Pudding.Plan
  alias Pudding.Project.{Beam, Capture, Manifest}

  @doc "Runs one fresh verification in a new scratch directory."
  @spec run(plan :: map(), files :: map(), directory :: Path.t()) ::
          {:ok, map(), map()} | {:error, term()}
  def run(plan, files, directory) do
    if Enum.all?(Map.keys(files), &Manifest.safe_name?/1),
      do: verify(plan, files, directory),
      else: {:error, :unsafe_name}
  end

  defp verify(plan, files, directory) do
    stage(directory, files)
    beam = Path.join(directory, "beam")
    args = ["elixir", "-pa", Application.app_dir(:lynx, "ebin"), "-pa", beam, "direct.exs"]
    generated = Path.join(directory, "generated")
    typecheck = types(plan)

    with :ok <- command(directory, args, [], :proof_incomplete),
         {:ok, direct} <- read_report(directory, plan),
         {:ok, sources} <- sources(generated, plan),
         :ok <- definitions(plan, sources),
         :ok <- check_types(directory, generated, typecheck),
         {:ok, predicates} <- predicates(directory, plan),
         {:ok, export} <- File.read(Path.join(directory, "proof.ndjson")),
         true <- byte_size(export) > 0 do
      results = %{
        "Claims.lean" => typecheck,
        "direct.json" => Manifest.canonical(direct),
        "proof.ndjson" => export
      }

      {:ok, direct, results |> Map.merge(sources) |> Map.merge(predicates)}
    else
      false -> {:error, :empty_export}
      {:error, _} = error -> error
    end
  end

  defp stage(directory, files) do
    File.mkdir!(Path.join(directory, "beam"))

    for {name, bytes} <- files do
      path = Path.join(directory, name)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, bytes, [:exclusive])
    end
  end

  defp read_report(dir, plan) do
    with {:ok, bytes} <- File.read(Path.join(dir, "direct.json")),
         {:ok, %{"modules" => modules, "samples" => samples} = data} <- JSON.decode(bytes),
         true <- is_map(samples) and map_size(samples) > 0,
         :ok <- reports(plan, modules) do
      {:ok, data}
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_direct_report}
    end
  end

  @doc "Checks exact module and theorem coverage. Names alone do not authorize a claim."
  @spec reports(plan :: map(), reports :: term()) :: :ok | {:error, atom()}
  def reports(plan, reports) when is_list(reports) do
    expected = Map.new(Plan.modules(plan), &{&1, []})
    names = Enum.map(plan["claims"], &Plan.name/1)
    expected = Map.put(expected, plan["module"] <> "._laws", names)

    if length(reports) == map_size(expected) and Enum.all?(reports, &fresh?/1) and
         Map.new(reports, &{&1["module"], &1["theorems"]}) == expected,
       do: :ok,
       else: {:error, :missing_obligation}
  end

  def reports(_plan, _reports), do: {:error, :invalid_direct_report}

  defp fresh?(%{
         "module" => _,
         "status" => "ok",
         "cached" => false,
         "diagnostics" => 0,
         "theorems" => _
       }),
       do: true

  defp fresh?(_report), do: false

  defp sources(dir, plan) do
    rows =
      for path <- Path.wildcard(Path.join(dir, "**/*.lean")) do
        relative = Path.relative_to(path, dir)

        {String.replace(Path.rootname(relative), "/", "."),
         {"generated/" <> relative, File.read!(path)}}
      end

    if Enum.sort(Enum.map(rows, &elem(&1, 0))) == Plan.modules(plan),
      do: {:ok, Map.new(rows, &elem(&1, 1))},
      else: {:error, :translation_inventory_mismatch}
  end

  defp definitions(plan, sources) do
    Enum.reduce_while(plan["definitions"], :ok, fn {module, expected}, :ok ->
      name = "generated/" <> String.replace(module, ".", "/") <> ".lean"

      if Manifest.digest(Map.fetch!(sources, name)) == expected,
        do: {:cont, :ok},
        else: {:halt, {:error, {:predicate_changed, module}}}
    end)
  end

  defp predicates(directory, plan) do
    if Map.has_key?(plan["inputs"], "predicates.ex") do
      with {:ok, bytes} <- File.read(Path.join(directory, "predicates.beam")),
           {:ok, %{module: module}} <- Beam.preflight(bytes),
           true <- Atom.to_string(module) == plan["module"] do
        {:ok, %{"predicates.beam" => bytes}}
      else
        _ -> {:error, :invalid_predicate_beam}
      end
    else
      {:ok, %{}}
    end
  end

  @doc "Builds an independent Lean check of the exact quantified types of the requested theorems."
  @spec types(plan :: map()) :: binary()
  def types(plan) do
    header = "import Lean\nimport #{plan["module"]}._laws\nopen Lean\n"
    header <> Enum.map_join(Enum.with_index(plan["claims"]), "\n", &type(plan, &1))
  end

  defp type(plan, {claim, i}) do
    args = claim["arguments"]
    vars = Enum.join(args, " ")
    canonical = Enum.map_join(args, " → ", &"Lynx.Term.Canonical #{&1}")

    predicate = fn key ->
      "#{plan["module"]}.«#{claim[key]}/#{length(args)}» #{vars} = Except.ok Lynx.Term.true"
    end

    """
    def required#{i} : Prop := ∀ (#{vars} : Lynx.Term), #{canonical} →
      #{predicate.("requires")} → #{predicate.("ensures")}

    run_cmd do
      let .thmInfo checked ← getConstInfo ``#{Plan.theorem(plan, claim)} | throwError "missing theorem"
      let expected ← getConstInfo ``required#{i}
      unless checked.levelParams.isEmpty && checked.type == expected.value! do
        throwError "statement mismatch {checked.name}\\n{checked.type}\\n{expected.value!}"
      let .defnInfo post ← getConstInfo ``#{plan["module"]}.«#{claim["ensures"]}/#{length(args)}» |
        throwError "missing postcondition"
      unless post.value.getUsedConstants.contains ``#{Plan.target(claim)} do
        throwError "postcondition does not reference the named target {post.name}"
    """
  end

  defp check_types(directory, generated, source) do
    File.write!(Path.join(directory, "Claims.lean"), source, [:exclusive])
    {:ok, lynx} = Capture.lynx_root()
    libraries = Path.join(lynx, "Lean/.lake/build/lib/lean")

    command(
      directory,
      ["lean", "Claims.lean"],
      [{"LEAN_PATH", generated <> ":" <> libraries}],
      :statement_mismatch
    )
  end

  defp command(directory, args, extra, reason) do
    env = clean_env() ++ [{"LEAN_NUM_THREADS", "2"}, {"LYNX_JOBS", "2"}] ++ extra
    opts = [cd: directory, env: env, stderr_to_stdout: true]

    case System.cmd("timeout", ["600" | args], opts) do
      {_, 0} -> :ok
      {_, 124} -> {:error, :timeout}
      {diagnostic, _} -> {:error, {reason, String.slice(diagnostic, 0, 4096)}}
    end
  end

  defp clean_env do
    keep = ~w(PATH HOME USER LANG LC_ALL TMPDIR ELAN_HOME)
    for key <- Map.keys(System.get_env()), key not in keep, do: {key, nil}
  end
end
