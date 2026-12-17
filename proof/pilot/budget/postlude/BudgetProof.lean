module

public import Elixir.Pilot.Budget

@[expose] public section

namespace BudgetProof
open Lynx
open Term.Bitstring
open Elixir.Pilot.Budget
open Erlang.erlang

set_option maxRecDepth 4096
set_option maxHeartbeats 2000000

private abbrev B (bytes : List UInt8) : Term :=
  .bitstring ⟨bytes.toArray⟩ 0 (valid_aligned _)

private theorem tail (bytes : List UInt8) : matchTail (B bytes) (.atom "all") 8 := by
  simp [matchTail, bitSize]
  split <;> omega

private theorem as_bytes (input : Term) (h : «binary/1» input = .ok Term.true) :
    ∃ bs, input = B bs := by
  cases input <;> simp [«binary/1», «is_binary/1»] at h
  rename_i bytes bits validBits
  by_cases aligned : bits = 0
  · subst bits
    obtain ⟨⟨bs⟩⟩ := bytes
    exact ⟨bs, rfl⟩
  · simp [aligned] at h

-- The explicit counter counts one visited byte per nonempty recursive step.
-- It is not a cost semantics for BEAM reductions, allocation or time.
private theorem count (bs : List UInt8) :
    «visits/1» (B bs) = .ok (.integer bs.length) := by
  induction bs with
  | nil => simp [«visits/1», matchEnd_byte_nil]
  | cons b bs ih =>
    rw [«visits/1».eq_def]
    simp [matchEnd_byte, matchInteger_byte, extract, tail, ih, Int.add_comm]

theorem accounted (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «accounted/1» input = .ok Term.true := by
  obtain ⟨bs, rfl⟩ := as_bytes input requires
  simp [«accounted/1», count, «byte_size/1», ByteArray.size, «=:=/2»]

-- Both functions pass the same exact output contract even though the eager
-- version first consumes the entire input, including bytes it will discard.
theorem preview_exact (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «preview_exact/1» input = .ok Term.true := by
  obtain ⟨bs, rfl⟩ := as_bytes input requires
  by_cases h : (bs.length : Int) ≤ 32
  · have h' : ¬ (32 : Int) < bs.length := by omega
    simp [«preview_exact/1», «preview/1», «eager_preview/1», count, «byte_size/1»,
      ByteArray.size, h, h', «=:=/2»]
  · have h' : (32 : Int) < bs.length := by omega
    simp [«preview_exact/1», «preview/1», «eager_preview/1», count, «byte_size/1»,
      ByteArray.size, h, h', «=:=/2»]

end BudgetProof
