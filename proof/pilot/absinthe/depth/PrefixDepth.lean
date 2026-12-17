module

import Lean
public import PrefixProof

@[expose] public section

namespace PrefixDepth
open Lynx Term.Bitstring Elixir.Pilot.Prefix
open Elixir.Absinthe.Adapter.LanguageConventions Elixir.Absinthe.Utils

set_option maxRecDepth 4096
set_option maxHeartbeats 2000000

abbrev Adapter := Term → Term → Except Lynx.Exception Term

-- Read the public equation theorem. Abstract exactly the adapter constant
-- on its right side, so the resulting function takes the recursive call as
-- a parameter. No hand-written model of the adapter or its recursion.
open Lean Meta Elab Tactic in
noncomputable def step : Adapter → Adapter := by
  run_tac
    let info ← getConstInfo ``«to_internal_name/2».eq_def
    let body ← forallTelescope info.type fun args prop => do
      let some (_, lhs, rhs) := prop.eq? | throwError "expected equation"
      let f := mkConst ``«to_internal_name/2»
      unless args.size == 2 && lhs == mkAppN f args && rhs.getUsedConstants.contains f.constName! do
        throwError "unexpected adapter equation"
      withLocalDeclD `next (← inferType f) fun next => do
        let opened := rhs.replace fun sub => if sub == f then some next else none
        if opened.getUsedConstants.contains f.constName! then
          throwError "unexpected self-reference"
        mkLambdaFVars (#[next] ++ args) opened
    closeMainGoalUsing `step fun _ _ => pure body

-- Supplying the original adapter must recover the original equation.
theorem unfoldOnce (input role : Term) :
    «to_internal_name/2» input role = step «to_internal_name/2» input role :=
  «to_internal_name/2».eq_def input role

private theorem succeeds {action : Except Lynx.Exception Term}
    {next : Term → Except Lynx.Exception Term}
    (p : (action >>= next) = .ok Term.true) :
    ∃ result, next result = .ok Term.true := by
  cases action with
  | error => contradiction
  | ok x => exact ⟨x, p⟩

-- The already checked progress condition rules out another matching
-- pair on any suffix that the real splitter returns.
private theorem clean {input front suffix tail : Term}
    (p : «progress/1» input = .ok Term.true)
    (s : «split_double_underscores/1» input = .ok (.tuple #[front, suffix]))
    (m : matchInteger suffix (.integer 16) 1 false false = some (.integer 24415, tail))
    (t : matchTail tail (.atom "all") 8 = true) : False := by
  simp [«progress/1», s, m, extract, t] at p
  obtain ⟨_, good⟩ := succeeds p
  rw [Lynx.Except.andAlso_eq] at good
  obtain ⟨_, impossible⟩ := succeeds good
  split at impossible <;> simp [Term.true] at impossible

-- The only relevant recursive results are for the returned suffix.
private theorem agree (input role : Term) (f g : Adapter)
    (h : ∀ front suffix, «split_double_underscores/1» input = .ok (.tuple #[front, suffix]) →
      f suffix role = g suffix role) : step f input role = step g input role := by
  simp only [step]
  split
  · rfl
  · simp only [extract]
    split
    · split
      · split
        · cases s : «split_double_underscores/1» input with
          | error => rfl
          | ok splitResult =>
            simp only [Bind.bind, Except.bind]
            split
            · rw [h _ _ s]
            · rfl
        · rfl
      · rfl
    · rfl

-- The deeper continuation can be arbitrary, even an error on every input.
-- This is a bound on dependence in the equation, not elapsed execution.
theorem twoUnfoldings (input role : Term) (requires : «binary/1» input = .ok Term.true) (next : Adapter) :
    step (step next) input role = «to_internal_name/2» input role := by
  rw [unfoldOnce]
  apply agree
  intro front suffix s
  rw [unfoldOnce]
  simp only [step]
  split
  · rfl
  · simp only [extract]
    split
    · split
      · split
        · have progress := PrefixProof.progress input requires
          exact False.elim (clean progress s (by assumption) (by assumption))
        · rfl
      · rfl
    · rfl

private abbrev B (bytes : List UInt8) : Term := .bitstring ⟨bytes.toArray⟩ 0 (valid_aligned _)

-- On the two bytes "__", an empty binary and exhaustion as replies to
-- the first recursive call produce different results. One is insufficient.
theorem oneInsufficient :
    ∃ input role, «binary/1» input = .ok Term.true ∧ role = Term.atom "field" ∧
      ∃ f g, step f input role ≠ step g input role := by
  have word : matchInteger (B [95, 95]) (.integer 16) 1 false false =
      some (.integer 24415, B []) := by rfl
  have empty : matchInteger (B []) (.integer 16) 1 false false = none := by rfl
  have tail : matchTail (B []) (.atom "all") 8 := by rfl
  have tr : «trim_double_underscores/1» (B [95, 95]) = .ok (B []) := by
    rw [«trim_double_underscores/1».eq_def]
    simp [word, extract, tail]
    rw [«trim_double_underscores/1».eq_def]
    simp [empty, extract]
  have sp : «split_double_underscores/1» (B [95, 95]) = .ok (.tuple #[B [95, 95], B []]) := by
    unfold «split_double_underscores/1»
    rw [tr]
    rfl
  refine ⟨B [95, 95], .atom "field", rfl, rfl, fun _ _ => .ok (B []),
    fun _ _ => .error .exhausted, ?_⟩
  simp only [step, word, extract, tail, sp]
  intro h
  contradiction

end PrefixDepth
