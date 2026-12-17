defmodule Pudding.VerificationTest do
  use ExUnit.Case, async: true
  alias Pudding.{Plan, Verification}

  @plan File.read!("proof/pilot/archive/plan.json") |> JSON.decode!()
  @expected Enum.map(@plan["claims"], &Plan.name/1)
  @reports (for mod <- Plan.modules(@plan) do
              names = if String.ends_with?(mod, "._laws"), do: @expected, else: []

              %{
                "module" => mod,
                "status" => "ok",
                "cached" => false,
                "diagnostics" => 0,
                "theorems" => names
              }
            end)

  test "only a complete fresh report with the exact module and claim inventory passes" do
    assert :ok = Verification.reports(@plan, @reports)
    law = Enum.find(@reports, &(&1["theorems"] != []))
    other = @reports -- [law]

    for change <- [
          %{"status" => "skipped"},
          %{"status" => "error"},
          %{"cached" => true},
          %{"diagnostics" => 1},
          %{"theorems" => []},
          %{"theorems" => [hd(@expected)]},
          %{"theorems" => [hd(@expected), hd(@expected)]}
        ] do
      assert {:error, _} = Verification.reports(@plan, [Map.merge(law, change) | other])
    end

    for reports <- [[], other, [law], [law | @reports], tl(@reports), [%{} | other]] do
      assert {:error, _} = Verification.reports(@plan, reports)
    end
  end

  test "the type check pins each predicate and quantifier independently of returned names" do
    [binary, wrapper] = @plan["claims"]
    weaker = %{wrapper | "name" => binary["name"]}
    generated = Verification.types(@plan)
    refute Verification.types(%{@plan | "claims" => [weaker, wrapper]}) == generated
    assert generated =~ "Lynx.Term.Canonical input"
    assert generated =~ "Elixir.ArchivePath.Laws.«binary_contract_requires/1» input"
    assert generated =~ "Elixir.ArchivePath.Laws.«binary_contract_ensures/1» input"
    assert generated =~ "Elixir.ArchivePath.Fixed.«validate/1»"
    assert generated =~ "getUsedConstants"
  end

  @tag :tmp_dir
  test "an unsafe input key fails before any staging or execution", %{tmp_dir: dir} do
    assert {:error, :unsafe_name} = Verification.run(@plan, %{"dir/../outside" => "bad"}, dir)
    assert File.ls!(dir) == []
  end
end
