defmodule Pudding.Review do
  @moduledoc """
  Deterministic observations for a maintainer. Reporting a successful direct
  proof and a matching build never escalates the product outcome to proved.
  """

  alias Pudding.{Plan, Result}
  alias Pudding.Project.Manifest

  @doc "Constructs a review after the inventory, type, input and freshness checks pass."
  @spec report(plan :: map(), context :: map(), files :: map(), direct :: map()) :: map()
  def report(plan, context, files, direct) do
    claims = Enum.map(plan["claims"], &Plan.theorem(plan, &1))
    export = Manifest.digest(files["proof.ndjson"])
    binding = Manifest.digest(files["plan.json"])
    targets = plan["claims"] |> Enum.map(& &1["target"]) |> Enum.uniq() |> Enum.join(", ")

    {:ok, result} =
      Result.new(%{
        schema_version: 1,
        authority: :direct_lynx,
        outcome: :unknown,
        reason: :direct_proof_without_receipt,
        contract: %{id: plan["id"], state: Plan.approval(files)},
        target: targets,
        assumptions: plan["assumptions"],
        conformance: :unassessed,
        freshness: :current,
        required_claims: claims,
        established_claims: claims,
        evidence: [binding, export]
      })

    %{
      "format" => "pudding.review/1",
      "plan_sha256" => binding,
      "binding" => "candidate",
      "trust" => "kernel",
      "premise" => "Lynx.Term.Canonical for each input",
      "partial_fixpoints" => Map.get(plan, "partial_fixpoints", []),
      "observation" => result |> Map.from_struct() |> JSON.encode!() |> JSON.decode!(),
      "obligations" => plan["claims"],
      "predicate_sha256" => plan["definitions"],
      "exclusions" => plan["exclusions"],
      "build" => context,
      "beam_checks" => direct["samples"],
      "export_sha256" => export,
      "independent_replay" => "separate"
    }
  end

  @doc "Lists the previous and current policy, proof and build differences for a reviewer."
  @spec changes(previous :: map(), current :: map()) :: map()
  def changes(previous, current) do
    old = previous["metadata"]
    new = current["metadata"]

    %{
      "previous" => previous["id"],
      "current" => current["id"],
      "policy" => delta(policy(old), policy(new)),
      "build" => delta(old["build"], new["build"]),
      "changed_files" => Map.keys(delta(previous["files"], current["files"])) |> Enum.sort()
    }
  end

  defp policy(metadata) do
    fields = ~w(obligations predicate_sha256 exclusions trust premise binding partial_fixpoints)
    obs = Map.take(metadata["observation"], ~w(contract assumptions required_claims))
    Map.merge(Map.take(metadata, fields), obs)
  end

  defp delta(old, new) do
    for key <- Enum.uniq(Map.keys(old) ++ Map.keys(new)),
        old[key] != new[key],
        into: %{},
        do: {key, %{"from" => old[key], "to" => new[key]}}
  end
end
