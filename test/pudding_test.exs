defmodule PuddingTest do
  use ExUnit.Case, async: true

  alias Pudding.Project.Manifest

  @plan "proof/pilot/budget/plan.json"

  @tag :tmp_dir
  test "a proposal cannot substitute its own plan or overwrite a review", %{tmp_dir: dir} do
    assert {:error, :plan_pin_mismatch} = Pudding.review(@plan, "", dir <> "/missing")
    refute File.exists?(dir <> "/missing")
    assert {:error, :already_exists} = Pudding.review(@plan, Manifest.file_digest!(@plan), dir)
  end

  @tag :tmp_dir
  test "a freshly rehashed replacement is not the separately retained review", %{tmp_dir: dir} do
    bundle = dir <> "/bundle"
    assert {:ok, manifest} = Manifest.seal(bundle, %{}, %{"proof.ndjson" => "other"})
    assert {:error, :bundle_pin_mismatch} = Pudding.load(bundle, String.duplicate("0", 64))
    assert {:error, :invalid_review} = Pudding.load(bundle, manifest["id"])

    assert {:error, :bundle_pin_mismatch} =
             Pudding.replay(@plan, Manifest.file_digest!(@plan), bundle, "wrong")
  end
end
