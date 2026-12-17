defmodule Pudding.Contracts.IdentityTest do
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)
  @candidate "test/fixtures/contracts/candidates/archive-path-v1.json"
  @accepted "test/fixtures/contracts/accepted/archive-path-v1.json"
  @candidate_sha256 "f576679bad86234b75c59241be674e2cfab0bf0c704cdef8845f516057ea8d7f"

  test "the owner-accepted candidate and its frozen executable sources retain their identity" do
    candidate_bytes = File.read!(Path.join(@root, @candidate))
    candidate = :json.decode(candidate_bytes)
    accepted = @root |> Path.join(@accepted) |> File.read!() |> :json.decode()

    assert sha256(candidate_bytes) == @candidate_sha256
    assert accepted["candidate_sha256"] == @candidate_sha256
    assert accepted["candidate_path"] == @candidate
    assert accepted["contract_id"] == candidate["contract_id"]
    assert accepted["state"] == "accepted"
    assert accepted["selected_option"] == "accept: Accept this exact contract identity"
    assert candidate["state"] == "candidate"

    policy = candidate["executable_policy"]
    assert sha256(File.read!(Path.join(@root, policy["path"]))) == policy["sha256"]

    # Compare the current named predicates with the owner-accepted law bodies.
    initial = File.read!(Path.join(@root, "proof/validator/contract/initial-laws.ex.txt"))
    current = File.read!(Path.join(@root, candidate["initial_law_source"]["path"]))
    assert sha256(initial) == candidate["initial_law_source"]["sha256"]
    initial_predicates = law_predicates(initial)
    assert length(initial_predicates) == 6
    assert named_predicates(current) == initial_predicates

    bindings =
      @root
      |> Path.join("proof/validator/contract/proof-inputs.json")
      |> File.read!()
      |> :json.decode()

    for {path, digest} <- bindings do
      assert sha256(File.read!(Path.join(@root, path))) == digest, path
    end
  end

  defp law_predicates(source) do
    {:__block__, _, modules} = source |> Code.string_to_quoted!() |> strip_metadata()

    for {:defmodule, _, [module, [do: {:__block__, _, definitions}]]} <- modules,
        {:law, _, [{name, _, args}, opts]} <- definitions,
        {option, suffix} <- [requires: "requires", expects: "ensures"] do
      {module, "#{name}_#{suffix}", args, Keyword.fetch!(opts, option)}
    end
    |> Enum.sort()
  end

  defp named_predicates(source) do
    {:__block__, _, modules} = source |> Code.string_to_quoted!() |> strip_metadata()

    for {:defmodule, _, [module, [do: {:__block__, _, definitions}]]} <- modules,
        {:def, _, [{name, _, args}, [do: body]]} <- definitions,
        String.ends_with?(Atom.to_string(name), ["_requires", "_ensures"]) do
      {module, Atom.to_string(name), args, body}
    end
    |> Enum.sort()
  end

  defp strip_metadata(ast) do
    Macro.prewalk(ast, fn
      {name, metadata, args} when is_list(metadata) -> {name, [], args}
      node -> node
    end)
  end

  defp sha256(bytes), do: :sha256 |> :crypto.hash(bytes) |> Base.encode16(case: :lower)
end
