defmodule Pudding.CLITest do
  use ExUnit.Case, async: true
  import ExUnit.CaptureIO
  alias Pudding.{CLI, Project.Manifest}

  @plan "proof/pilot/budget/plan.json"

  @tag :tmp_dir
  test "a valid pin cannot make an unsupported plan a success", %{tmp_dir: dir} do
    file = Path.join(dir, "unsupported.json")
    spec = File.read!(@plan) |> JSON.decode!() |> Map.put("cutoffs", ["Enum"])
    File.write!(file, JSON.encode!(spec))
    out = Path.join(dir, "result")

    log =
      capture_io(fn ->
        assert_raise Mix.Error, ~r/unsupported/i, fn ->
          CLI.run(:review, [
            "--json",
            "--plan",
            file,
            "--pin",
            Manifest.file_digest!(file),
            "--out",
            out
          ])
        end
      end)

    assert %{"error" => %{"outcome" => "unsupported", "reason" => "unsupported_plan"}} =
             JSON.decode!(log)

    refute File.exists?(out)
  end

  @tag :tmp_dir
  test "a failed pin is unknown and emits no review", %{tmp_dir: dir} do
    out = Path.join(dir, "result")

    log =
      capture_io(fn ->
        assert_raise Mix.Error, ~r/unknown/i, fn ->
          CLI.run(:review, ["--plan", @plan, "--pin", "bad", "--out", out, "--json"])
        end
      end)

    assert %{"error" => %{"outcome" => "unknown", "reason" => "plan_pin_mismatch"}} =
             JSON.decode!(log)

    refute File.exists?(out)
  end

  @tag :tmp_dir
  test "both previous-bundle arguments must be supplied together", %{tmp_dir: dir} do
    for flag <- ["--against", "--previous-id"] do
      assert_raise Mix.Error, ~r/Provide both/, fn ->
        CLI.run(:review, ["--plan", @plan, "--pin", "bad", "--out", dir, flag, "other"])
      end
    end
  end
end
