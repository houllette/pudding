module

public import Elixir.Pilot.FieldValue

@[expose] public section

namespace FieldProof
open Lynx
open Term.Bitstring
open Elixir.Pilot.FieldValue
open Elixir.Bandit.Headers

set_option maxRecDepth 4096
set_option maxHeartbeats 2000000

private abbrev B (bytes : List UInt8) : Term :=
  .bitstring ⟨bytes.toArray⟩ 0 (valid_aligned _)

private theorem tail (bytes : List UInt8) : matchTail (B bytes) (.atom "all") 8 := by
  simp [matchTail, bitSize]
  split <;> omega

private theorem check_step (b : UInt8) (bs : List UInt8) :
    «field_value_valid?/1» (B (b :: bs)) =
      if (b.toNat : Int) = 9 ∨ (32 ≤ (b.toNat : Int) ∧ (b.toNat : Int) ≠ 127) then
        «field_value_valid?/1» (B bs) else .ok Term.false := by
  rw [«field_value_valid?/1».eq_def]
  simp [matchEnd_byte, matchInteger_byte, extract, tail]
  have bound : b.toNat < 256 := b.toNat_lt
  repeat' first | rfl | omega | split

private theorem expected_step (b : UInt8) (bs : List UInt8) :
    «expected/1» (B (b :: bs)) =
      if (b.toNat : Int) = 9 ∨ (32 ≤ (b.toNat : Int) ∧ (b.toNat : Int) ≠ 127) then
        «expected/1» (B bs) else .ok Term.false := by
  rw [«expected/1».eq_def]
  simp [matchEnd_byte, matchInteger_byte, extract, tail]
  by_cases small : (b.toNat : Int) < 32 <;> simp only [small, ↓reduceIte]
  all_goals repeat' first | rfl | omega | split
  all_goals simp at * <;> omega

-- Show normal return with the same answer. Equality of two exceptions would
-- not imply either predicate returned true.
private theorem both (bs : List UInt8) :
    ∃ answer, «field_value_valid?/1» (B bs) = .ok answer ∧ «expected/1» (B bs) = .ok answer := by
  induction bs with
  | nil =>
    refine ⟨Term.true, ?_, ?_⟩ <;>
      simp [«field_value_valid?/1», «expected/1», matchEnd_byte_nil, Term.true]
  | cons b bs ih =>
    rw [check_step, expected_step]
    split
    · exact ih
    · exact ⟨_, rfl, rfl⟩

theorem exact (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «exact/1» input = .ok Term.true := by
  cases input <;> simp [«binary/1», Erlang.erlang.«is_binary/1»] at requires
  rename_i bytes bits validBits
  by_cases aligned : bits = 0
  · subst bits
    obtain ⟨⟨bs⟩⟩ := bytes
    obtain ⟨answer, h, h'⟩ := both bs
    change «exact/1» (B bs) = _
    simp [«exact/1», h, h', Erlang.erlang.«=:=/2»]
  · simp [aligned] at requires

end FieldProof
