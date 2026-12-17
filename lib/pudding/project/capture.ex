defmodule Pudding.Project.Capture do
  @moduledoc """
  Snapshot of a trusted, already compiled Mix host. Only explicitly named
  modules are passed to the separate proof VM. The expected module inventory
  is checked again against the actual reports after verification.
  """
  alias Pudding.Project.{Beam, Manifest}

  @doc "Reads one named BEAM only if its identity and debug backend are unambiguous."
  @spec read(name :: String.t(), paths :: [Path.t()]) :: {:ok, binary()} | {:error, term()}
  def read(name, paths) do
    candidates =
      for dir <- paths,
          path = Path.join(dir, name <> ".beam"),
          File.regular?(path),
          do: %{"module" => name, "path" => path}

    with {:ok, index} <- Beam.index(candidates),
         {:ok, %{"path" => path} = item} <- Map.fetch(index, name),
         {:ok, bytes} <- File.read(path),
         {:ok, info} <- Beam.preflight(bytes),
         true <- Atom.to_string(info.module) == name,
         :ok <- selected(info, item) do
      {:ok, bytes}
    else
      :error -> {:error, {:missing_beam, name}}
      false -> {:error, {:module_substitution, name}}
      {:error, _} = error -> error
    end
  end

  defp selected(info, item) do
    if :erlang.module_loaded(info.module),
      do: Beam.selected(info.module, Map.put(item, "sha256", info.sha256)),
      else: :ok
  end

  @doc "Captures the input files and tool identity needed to rerun the direct proof."
  @spec snapshot(plan :: map(), inputs :: map()) :: {:ok, map(), map()} | {:error, term()}
  def snapshot(plan, inputs) do
    with {:ok, modules} <- beams(plan["beams"] ++ plan["controls"]),
         {:ok, toolchain} <- toolchain(plan) do
      files =
        inputs
        |> Map.merge(modules)
        |> Map.put(
          "direct.exs",
          File.read!(Application.app_dir(:pudding, "priv/review/direct.exs"))
        )

      {:ok, files, toolchain}
    end
  end

  defp beams(names) do
    paths = Enum.map(:code.get_path(), &List.to_string/1)

    Enum.reduce_while(names, {:ok, %{}}, fn name, {:ok, acc} ->
      case read(name, paths) do
        {:ok, bytes} -> {:cont, {:ok, Map.put(acc, "beam/" <> name <> ".beam", bytes)}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp toolchain(plan) do
    with {:ok, lynx} <- lynx_root(),
         {:ok, packages} <- packages(Map.put(plan["packages"], "lynx", plan["toolchain"]["lynx"])),
         {lean, 0} <- System.cmd("lean", ["--version"]),
         {prefix, 0} <- System.cmd("lean", ["--print-prefix"]),
         true <- String.starts_with?(lean, "Lean (version " <> plan["toolchain"]["lean"] <> ","),
         true <- plan["toolchain"]["elixir"] == System.version(),
         true <- plan["toolchain"]["otp"] == otp_version() do
      {:ok, identity(lynx, packages, lean, String.trim(prefix))}
    else
      {:error, _} = error -> error
      _ -> {:error, :toolchain_mismatch}
    end
  end

  @doc false
  @spec lynx_root() :: {:ok, Path.t()} | {:error, atom()}
  def lynx_root do
    case Mix.Project.deps_paths()[:lynx] do
      nil -> {:error, :lynx_dependency_required}
      path -> check_root(path)
    end
  end

  # Lynx resolves the model relative to its own compile-time source path.
  # A relocated build cache can point at another checkout of the same version.
  @doc false
  @spec check_root(path :: Path.t()) :: {:ok, Path.t()} | {:error, atom()}
  def check_root(path) do
    expected = Application.app_dir(:lynx, "ebin/Elixir.Lynx.beam")

    with file when is_list(file) <- :code.which(Lynx),
         true <- List.to_string(file) == expected,
         {:ok, {Lynx, [compile_info: info]}} <- :beam_lib.chunks(file, [:compile_info]),
         true <- to_string(info[:source]) == Path.join(path, "lib/lynx.ex") do
      {:ok, path}
    else
      _ -> {:error, :lynx_build_path_mismatch}
    end
  end

  defp packages(versions) do
    Enum.reduce_while(versions, {:ok, %{}}, fn {name, version}, {:ok, acc} ->
      with file when is_list(file) <- :code.where_is_file(String.to_charlist(name <> ".app")),
           {:ok, [{:application, app, attrs}]} <- :file.consult(file),
           true <- Atom.to_string(app) == name and to_string(attrs[:vsn]) == version do
        item = %{"version" => version, "app_sha256" => Manifest.digest(File.read!(file))}
        {:cont, {:ok, Map.put(acc, name, item)}}
      else
        _ -> {:halt, {:error, {:package_mismatch, name, version}}}
      end
    end)
  end

  defp otp_version do
    [:code.root_dir(), "releases", System.otp_release(), "OTP_VERSION"]
    |> Path.join()
    |> File.read!()
    |> String.trim()
  end

  defp identity(lynx, packages, lean, prefix) do
    model = Path.join(lynx, "Lean/.lake/build")
    ebin = Application.app_dir(:lynx, "ebin")

    %{
      "otp" => otp_version(),
      "erts" => List.to_string(:erlang.system_info(:version)),
      "elixir" => System.version(),
      "mix_env" => Atom.to_string(Mix.env()),
      "mix_target" => Atom.to_string(Mix.target()),
      "lock_sha256" => Manifest.file_digest!(Mix.Project.config()[:lockfile]),
      "packages" => packages,
      "reviewer_sha256" => tree(Application.app_dir(:pudding, "ebin"), ["*.beam"]),
      "replay_script_sha256" =>
        Manifest.file_digest!(Application.app_dir(:pudding, "priv/review/replay.sh")),
      "lean" => String.trim(lean),
      "lean_sha256" => Manifest.file_digest!(Path.join(prefix, "bin/lean")),
      "lake_sha256" => Manifest.file_digest!(Path.join(prefix, "bin/lake")),
      "lynx_beams_sha256" => tree(ebin, ["*.beam"]),
      "runner_sha256" => Manifest.file_digest!(Path.join(model, "bin/Lynx-Runner")),
      "model_sha256" => tree(lynx, ~w(Lean/Lynx.lean Lean/Lynx/**/*.lean Lean/modules.json)),
      "olean_sha256" =>
        tree(
          model,
          ~w(lib/lean/**/*.olean lib/lean/**/*.olean.private lib/lean/**/*.olean.server)
        )
    }
  end

  defp tree(root, globs) do
    paths =
      Enum.flat_map(globs, fn glob ->
        case Path.wildcard(Path.join(root, glob)) do
          [] -> raise File.Error, reason: :enoent, action: "identify", path: Path.join(root, glob)
          paths -> paths
        end
      end)

    Map.new(paths, &{Path.relative_to(&1, root), Manifest.file_digest!(&1)})
    |> Manifest.canonical()
    |> Manifest.digest()
  end
end
