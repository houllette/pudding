defmodule Pudding.Plan do
  @moduledoc """
  Version-specific binding between a security policy and direct Lynx laws.

  The SHA-256 pin must come from outside the proposed change. A plan is trusted
  code, including its Elixir checks and Lean proof sources. Pinning alone does
  not confer policy approval. This pilot supports only kernel laws with an
  explicit precondition, postcondition and named arguments.
  """
  alias Pudding.Project.Manifest

  @fields ~w(version id module postlude claims beams controls packages assumptions exclusions toolchain definitions inputs)
  @claim_fields ~w(name requires ensures target arguments expectation)
  @arguments ~w(input left selected right)
  @module_pattern ~r/\AElixir(?:\.[A-Z][a-zA-Z0-9_]*)+\z/
  @identifier ~r/\A[a-z][a-zA-Z0-9_]*\z/
  @hash ~r/\A[a-f0-9]{64}\z/
  @target ~r/\A(.+)\.([a-z][a-zA-Z0-9_]*[?!]?\/(?:0|[1-9][0-9]*))\z/
  # Only this pre-existing record carries acceptance. A new plan, even
  # separately pinned, cannot manufacture an owner decision.
  @accepted_record "a5e98649589a7ef637e672871af17de018a2a0854749cb589e0e4a33fdf72663"

  @doc "Checks a plan and reads each protected input exactly once."
  @spec load(path :: Path.t(), pin :: String.t()) ::
          {:ok, map(), map()} | {:error, term()}
  def load(path, pin) do
    with {:ok, bytes} <- File.read(path),
         {:ok, plan} <- decode(bytes, pin),
         {:ok, inputs} <- inputs(plan, Path.dirname(path)),
         :ok <- check_approval(plan, inputs) do
      {:ok, plan, Map.put(inputs, "plan.json", bytes)}
    end
  end

  @doc "Parses a pinned plan without allowing duplicate JSON keys or extra fields."
  @spec decode(bytes :: binary(), pin :: String.t()) :: {:ok, map()} | {:error, atom()}
  def decode(bytes, pin) do
    with true <- Manifest.digest(bytes) == pin,
         {plan, nil, ""} when is_map(plan) <- JSON.decode(bytes, nil, object_finish: &unique/2) do
      cond do
        Map.has_key?(plan, "cutoffs") -> {:error, :unsupported_plan}
        valid?(plan) -> {:ok, plan}
        true -> {:error, :invalid_plan}
      end
    else
      false -> {:error, :plan_pin_mismatch}
      _ -> {:error, :invalid_json}
    end
  rescue
    ArgumentError -> {:error, :invalid_json}
  end

  defp unique(pairs, acc) do
    map = Map.new(pairs)
    if map_size(map) != length(pairs), do: raise(ArgumentError, "duplicate JSON key")
    {map, acc}
  end

  @doc "The recorded policy state for inputs returned by load/2."
  @spec approval(inputs :: map()) :: :accepted | :candidate
  def approval(%{"acceptance.json" => record}) do
    if Manifest.digest(record) == @accepted_record, do: :accepted, else: :candidate
  end

  def approval(_inputs), do: :candidate

  @doc "Expected report inventory, including the proof module and generated law namespace."
  @spec modules(plan :: map()) :: [String.t()]
  def modules(plan) do
    ([plan["module"], plan["postlude"], plan["module"] <> "._laws"] ++
       Enum.map(plan["beams"], &lean_module/1))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "Translated law name, including arity."
  @spec name(claim :: map()) :: String.t()
  def name(claim), do: claim["name"] <> "/" <> to_string(length(claim["arguments"]))

  @doc "Qualified Lean theorem for a pinned claim."
  @spec theorem(plan :: map(), claim :: map()) :: String.t()
  def theorem(plan, claim), do: plan["module"] <> "._laws.«" <> name(claim) <> "»"

  @doc "Qualified Lean function that must occur in the postcondition body."
  @spec target(claim :: map()) :: String.t()
  def target(claim) do
    [_, module, function] = Regex.run(@target, claim["target"])
    lean_module(module) <> ".«" <> function <> "»"
  end

  defp lean_module("Elixir." <> _ = module), do: module
  defp lean_module(module), do: "Erlang." <> module

  defp inputs(plan, base) do
    Enum.reduce_while(plan["inputs"], {:ok, %{}}, fn {name, input}, {:ok, acc} ->
      path = Path.expand(input["path"], base)

      with {:ok, %{type: :regular}} <- File.lstat(path),
           {:ok, bytes} <- File.read(path),
           true <- Manifest.digest(bytes) == input["sha256"] do
        {:cont, {:ok, Map.put(acc, name, bytes)}}
      else
        _ -> {:halt, {:error, {:input_mismatch, name}}}
      end
    end)
  end

  defp check_approval(plan, %{"acceptance.json" => record, "contract.json" => contract}) do
    id = plan["id"]
    hash = Manifest.digest(contract)

    names =
      Enum.map(
        plan["claims"],
        &String.replace_prefix(plan["module"] <> "." <> name(&1), "Elixir.", "")
      )

    with @accepted_record <- Manifest.digest(record),
         {:ok, %{"state" => "accepted", "contract_id" => ^id, "candidate_sha256" => ^hash}} <-
           JSON.decode(record),
         {:ok, %{"contract_id" => ^id, "required_claims" => claims}} <- JSON.decode(contract),
         true <- is_list(claims) and Enum.map(claims, & &1["id"]) == names do
      :ok
    else
      _ -> {:error, :contract_mismatch}
    end
  end

  defp check_approval(_plan, _inputs), do: :ok

  defp valid?(plan) do
    valid_header?(plan) and valid_toolchain?(plan) and valid_scope?(plan) and
      valid_claims?(plan) and valid_fixpoints?(plan) and valid_files?(plan)
  end

  defp valid_header?(plan) do
    (keys?(plan, @fields) or keys?(plan, ["partial_fixpoints" | @fields])) and
      plan["version"] === 1 and text?(plan["id"]) and
      matches?(plan["module"], @module_pattern) and
      matches?(plan["postlude"], ~r/\A[A-Z][a-zA-Z0-9_]*\z/)
  end

  defp valid_fixpoints?(plan) do
    targets = Enum.map(plan["claims"], & &1["target"])
    names = Map.get(plan, "partial_fixpoints", [])
    is_list(names) and distinct?(names) and Enum.all?(names, &(&1 in targets))
  end

  defp valid_toolchain?(%{"toolchain" => tools, "packages" => packages}) do
    keys?(tools, ~w(lynx lean elixir otp)) and tools["lynx"] == "0.4.0" and
      tools["lean"] == "4.36.0" and Enum.all?(Map.values(tools), &text?/1) and
      is_map(packages) and
      Enum.all?(packages, fn {app, version} -> matches?(app, @identifier) and text?(version) end)
  end

  defp valid_scope?(%{"beams" => beams, "controls" => controls} = plan) do
    strings?(plan["assumptions"]) and strings?(plan["exclusions"]) and
      is_list(beams) and is_list(controls) and distinct?(beams ++ controls) and
      Enum.all?(beams ++ controls, &(matches?(&1, @module_pattern) or matches?(&1, @identifier)))
  end

  defp valid_claims?(%{"claims" => claims} = plan) do
    scope = [plan["module"] | plan["beams"]]

    is_list(claims) and claims != [] and Enum.all?(claims, &valid_claim?(&1, scope)) and
      distinct?(Enum.map(claims, &name/1)) and
      distinct?(Enum.map(claims, &{&1["ensures"], length(&1["arguments"])}))
  end

  defp valid_claim?(claim, scope) do
    keys?(claim, @claim_fields) and
      Enum.all?(~w(name requires ensures), &matches?(claim[&1], @identifier)) and
      claim["requires"] != claim["ensures"] and
      valid_target?(claim["target"], scope) and text?(claim["expectation"]) and
      strings?(claim["arguments"]) and distinct?(claim["arguments"]) and
      Enum.all?(claim["arguments"], &(&1 in @arguments))
  end

  defp valid_target?(target, scope) do
    with true <- text?(target), [_, module, _] <- Regex.run(@target, target) do
      module in scope
    else
      _ -> false
    end
  end

  defp valid_files?(%{"definitions" => defs, "inputs" => inputs} = plan) do
    required = ["checks.exs", "postlude/" <> plan["postlude"] <> ".lean"]
    source = if plan["module"] in plan["beams"], do: [], else: ["predicates.ex"]

    is_map(defs) and Map.has_key?(defs, plan["module"]) and
      Enum.all?(defs, fn {name, hash} -> name in modules(plan) and matches?(hash, @hash) end) and
      file_set?(inputs, required ++ source)
  end

  defp file_set?(inputs, required) do
    (keys?(inputs, required) or keys?(inputs, required ++ ~w(acceptance.json contract.json))) and
      Enum.all?(inputs, fn {_name, spec} ->
        keys?(spec, ~w(path sha256)) and text?(spec["path"]) and matches?(spec["sha256"], @hash)
      end)
  end

  defp keys?(m, expected), do: is_map(m) and Enum.sort(Map.keys(m)) == Enum.sort(expected)
  defp distinct?(list), do: Enum.uniq(list) == list
  defp strings?(xs), do: is_list(xs) and xs != [] and Enum.all?(xs, &text?/1)
  defp text?(x), do: is_binary(x) and String.trim(x) != ""
  defp matches?(x, pattern), do: is_binary(x) and Regex.match?(pattern, x)
end
