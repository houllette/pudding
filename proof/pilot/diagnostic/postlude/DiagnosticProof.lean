module

public import Elixir.Pilot.Diagnostic

@[expose] public section

namespace DiagnosticProof
open Lynx
open Elixir.Pilot.Diagnostic
open Elixir.Absinthe.Blueprint.Input
open Erlang.erlang

set_option maxRecDepth 4096
set_option maxHeartbeats 2000000

private abbrev node (n : Int) := Term.map
  [(.atom "__struct__", .atom "Elixir.Absinthe.Blueprint.Input.Integer"),
   (.atom "errors", .nil), (.atom "flags", .map []), (.atom "schema_node", .atom "nil"),
   (.atom "source_location", .atom "nil"), (.atom "value", .integer n)]

private theorem keys (n : Int) : Term.getMapKeys [.atom "__struct__", .atom "value"] (node n) =
    [.atom "Elixir.Absinthe.Blueprint.Input.Integer", .integer n] := by rfl

theorem abbreviated (input : Term) (requires : «large/1» input = .ok Term.true) :
    «abbreviated/1» input = .ok Term.true := by
  cases input <;> simp [«large/1», «is_integer/1»] at requires
  rename_i n
  -- Decimal threshold 10^100 from the released guard.
  have h : 10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000 ≤
      (n.natAbs : Int) := by omega
  simp [«abbreviated/1»]
  rw [«inspect/1».eq_def]
  simp only [keys, «abs/1», «>=/2_integers», Except.ok_bind]
  rw [ite_eq_left h]
  rfl

end DiagnosticProof
