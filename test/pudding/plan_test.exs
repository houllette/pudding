defmodule Pudding.PlanTest do
  use ExUnit.Case, async: true

  alias Pudding.Plan
  alias Pudding.Project.Manifest

  @dir Path.expand("../../proof/pilot", __DIR__)

  test "original acceptance stays separate from the candidate Lynx 0.4 bindings" do
    pins =
      @dir
      |> Path.join("pins.sha256")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&String.split(&1, "  "))

    expected = for name <- ~w(absinthe archive bandit budget plug), do: name <> "/plan.json"
    assert Enum.sort(Enum.map(pins, &List.last/1)) == expected

    for [pin, relative] <- pins do
      path = Path.join(@dir, relative)
      name = Path.dirname(relative)
      assert {:ok, plan, files} = Plan.load(path, pin)
      assert Plan.approval(files) == if(name == "archive", do: :accepted, else: :candidate)
      assert files["plan.json"] == File.read!(path)
      assert Plan.modules(plan) |> Enum.member?(plan["module"] <> "._laws")
      assert Enum.all?(plan["claims"], &(Plan.theorem(plan, &1) =~ "._laws.«"))
      assert {:error, :plan_pin_mismatch} = Plan.load(path, String.duplicate("0", 64))
    end
  end

  test "ambiguous and downgraded plans are rejected even with a matching digest" do
    path = Path.join([@dir, "plug", "plan.json"])
    bytes = File.read!(path)
    plan = JSON.decode!(bytes)
    [first, second | _] = plan["claims"]

    for data <- [
          String.replace(bytes, ~s|"version": 1|, ~s|"version": 1, "version": 1|),
          JSON.encode!(%{plan | "claims" => []}),
          JSON.encode!(%{plan | "claims" => [first, first]}),
          JSON.encode!(%{plan | "claims" => [first, %{second | "ensures" => first["ensures"]}]}),
          JSON.encode!(%{plan | "claims" => [%{first | "target" => "Elixir.Other.not_here/1"}]}),
          JSON.encode!(%{plan | "claims" => [%{first | "target" => "Elixir.Plug.HTML.x»/1"}]}),
          JSON.encode!(%{plan | "claims" => [%{first | "requires" => first["ensures"]}]}),
          JSON.encode!(%{plan | "definitions" => %{}}),
          JSON.encode!(Map.put(plan, "accepted", true)),
          JSON.encode!(Map.put(plan, "partial_fixpoints", ["Elixir.Unlisted.run/1"])),
          JSON.encode!(Map.put(plan, "partial_fixpoints", [first["target"], first["target"]])),
          JSON.encode!(Map.put(plan, "cutoffs", ["Elixir.Plug.HTML"])),
          JSON.encode!(put_in(plan, ["toolchain", "lynx"], "0.3.0")),
          JSON.encode!(Map.put(plan, "trust", "native"))
        ] do
      assert {:error, _} = Plan.decode(data, Manifest.digest(data))
    end
  end

  @tag :tmp_dir
  test "the only accepted record is the frozen owner transcription", %{tmp_dir: dir} do
    source = Path.join(@dir, "archive")
    path = Path.join(dir, "plan.json")
    plan = File.read!(Path.join(source, "plan.json")) |> JSON.decode!()

    inputs =
      for {name, input} <- plan["inputs"], into: %{} do
        bytes = File.read!(Path.expand(input["path"], source))
        bytes = if name == "acceptance.json", do: bytes <> "\n", else: bytes
        target = Path.join(dir, name)
        File.mkdir_p!(Path.dirname(target))
        File.write!(target, bytes)
        {name, %{"path" => name, "sha256" => Manifest.digest(bytes)}}
      end

    File.write!(path, JSON.encode!(%{plan | "inputs" => inputs}))
    assert {:error, :contract_mismatch} = Plan.load(path, Manifest.file_digest!(path))
  end

  @tag :tmp_dir
  test "inputs are checked before a changed predicate or check can run", %{tmp_dir: dir} do
    File.cp_r!(Path.join(@dir, "plug"), dir)
    path = Path.join(dir, "plan.json")
    pin = Manifest.digest(File.read!(path))
    File.write!(Path.join(dir, "checks.exs"), "raise :must_not_run")
    assert {:error, {:input_mismatch, "checks.exs"}} = Plan.load(path, pin)
  end
end
