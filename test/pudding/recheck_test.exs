defmodule Pudding.RecheckTest do
  use ExUnit.Case, async: true
  alias Pudding.Recheck

  @hash String.duplicate("d", 64)
  @log """
  Lake version 5.0.0-src+611c117 (Lean version 4.36.0)
  #{@hash}  /inputs/proof.ndjson
  Running Lean paranoid kernel on solution
  Lean paranoid kernel accepts the solution
  lean4lean kernel accepts the solution
  nanoda kernel accepts the solution
  con-leche kernel accepts the solution
  con-ron kernel accepts the solution
  Lean default kernel accepts the solution
  Uses axioms: Classical.choice, Quot.sound, propext
  """

  test "a successful process still needs the expected identity, six kernels and axiom set" do
    assert {:ok, %{"sha256" => @hash}} = Recheck.check(@log, @hash)

    for bad <- [
          "",
          String.replace(@log, @hash, String.duplicate("f", 64)),
          String.replace(@log, "4.36.0", "4.35.0"),
          String.replace(@log, "611c117", "unknown"),
          @log <> "extra kernel timed out\n",
          String.replace(@log, "nanoda", "lean4lean"),
          String.replace(@log, "propext", "sorryAx"),
          @log <> "Uses axioms: extra\n",
          @log <> "nanoda kernel rejected the solution\n"
        ] do
      assert {:error, :incomplete_independent_check} = Recheck.check(bad, @hash)
    end
  end
end
