defmodule Pudding.ReviewTest do
  use ExUnit.Case, async: true

  alias Pudding.{Plan, Review}
  alias Pudding.Project.Manifest

  @plan "proof/pilot/budget/plan.json"

  defp observation do
    {:ok, plan, inputs} = Plan.load(@plan, Manifest.file_digest!(@plan))
    files = Map.put(inputs, "proof.ndjson", "test export")
    metadata = Review.report(plan, %{"otp" => "29.0.2"}, files, %{"samples" => %{"inputs" => 1}})
    %{"id" => "old", "metadata" => metadata, "files" => %{"beam/a" => %{"sha256" => "a"}}}
  end

  test "current observations keep model premises and the absence of approval visible" do
    meta = observation()["metadata"]
    assert meta["observation"]["outcome"] == "unknown"
    assert meta["observation"]["reason"] == "direct_proof_without_receipt"
    assert meta["observation"]["assumptions"] != []
    assert meta["observation"]["contract"]["state"] == "candidate"
    assert meta["observation"]["conformance"] == "unassessed"
    assert meta["binding"] == "candidate"
    assert meta["independent_replay"] == "separate"
    refute Pudding.Result.proved?(meta["observation"])
  end

  test "proof, model and policy changes have distinct reviewer-visible differences" do
    old = observation()
    new = old |> Map.put("id", "new") |> put_in(["files", "beam/a", "sha256"], "b")

    assert %{"changed_files" => ["beam/a"], "build" => build, "policy" => policy} =
             Review.changes(old, new)

    assert build == %{}
    assert policy == %{}

    new =
      new
      |> put_in(["metadata", "build", "otp"], "different")
      |> put_in(["metadata", "observation", "assumptions"], ["new premise"])
      |> put_in(["metadata", "partial_fixpoints"], ["M.f/1"])
      |> put_in(["metadata", "obligations", Access.at(0), "requires"], "narrow")

    diff = Review.changes(old, new)
    assert diff["build"] == %{"otp" => %{"from" => "29.0.2", "to" => "different"}}
    assert diff["policy"]["assumptions"]["to"] == ["new premise"]
    assert diff["policy"]["partial_fixpoints"]["from"] == []
    assert hd(diff["policy"]["obligations"]["to"])["requires"] == "narrow"
  end
end
