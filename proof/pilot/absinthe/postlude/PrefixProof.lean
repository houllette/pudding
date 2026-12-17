module

public import Elixir.Pilot.Prefix

@[expose] public section

namespace PrefixProof
open Lynx
open Term.Bitstring
open Elixir.Pilot.Prefix
open Elixir.Absinthe.Utils
open Erlang.erlang

set_option maxRecDepth 4096
set_option maxHeartbeats 2000000

private abbrev Bytes := List UInt8
private abbrev B (bs : Bytes) : Term :=
  .bitstring ⟨bs.toArray⟩ 0 (valid_aligned _)

private theorem tail (bs : Bytes) : matchTail (B bs) (.atom "all") 8 := by
  simp [matchTail, bitSize]
  split <;> omega

-- The shipped helper matches one 16-bit segment. The specification matches
-- two separate bytes and constructs the prefix without computing a slice.
private theorem word (b c : UInt8) (bs : Bytes) :
    matchInteger (B (b :: c :: bs)) (.integer 16) 1 false false =
      some (.integer ↑(b.toNat * 256 + c.toNat), B bs) := by
  simpa using matchInteger_bytes [b,c] bs (valid_aligned _) 16 rfl

private theorem short (bs : Bytes) (h : bs.length < 2) :
    matchInteger (B bs) (.integer 16) 1 false false = none := by
  simp [matchInteger, toBits_length_aligned, ByteArray.size]
  omega

private theorem part (front suffix : Bytes) :
    «binary_part/3» (B (front ++ suffix)) (.integer 0) (.integer front.length) =
      .ok (B front) := by
  have neg : ¬ ((front.length : Int) < 0) := by omega
  have e : (⟨(front ++ suffix).toArray⟩ : ByteArray).extract 0 front.length =
      ⟨front.toArray⟩ := by simp [ByteArray.ext_iff]
  simp [«binary_part/3», neg, ByteArray.size, e]
  omega

private def Clean : Bytes → Prop
  | b :: c :: _ => ¬ (b.toNat = 95 ∧ c.toNat = 95)
  | _ => True

private theorem decompose (bs : Bytes) :
    ∃ (front suffix : Bytes), bs = front ++ suffix ∧
      «trim_double_underscores/1» (B bs) = .ok (B suffix) ∧
      «reference/1» (B bs) = .ok (.tuple #[B front, B suffix]) ∧
      Clean suffix ∧ (front = [] ∨ ∃ xs, front = 95 :: 95 :: xs) := by
  match bs with
  | [] =>
    refine ⟨[], [], rfl, ?_, ?_, trivial, .inl rfl⟩
    · rw [«trim_double_underscores/1».eq_def]
      simp [short [] (by decide), extract]
    · rw [«reference/1».eq_def]
      simp [matchInteger_byte_nil, extract]
  | [b] =>
    refine ⟨[], [b], rfl, ?_, ?_, trivial, .inl rfl⟩
    · rw [«trim_double_underscores/1».eq_def]
      simp [short [b] (by simp), extract]
    · rw [«reference/1».eq_def]
      simp [matchInteger_byte, matchInteger_byte_nil, extract]
      split <;> rfl
  | b :: c :: rest =>
    by_cases pair : b.toNat = 95 ∧ c.toNat = 95
    · obtain ⟨front, suffix, splitRest, trim, ref, clean, _⟩ := decompose rest
      have hb : b = 95 := UInt8.toNat_inj.1 pair.1
      have hc : c = 95 := UInt8.toNat_inj.1 pair.2
      subst b c
      refine ⟨95 :: 95 :: front, suffix, by simp [splitRest], ?_, ?_, clean, .inr ⟨front, rfl⟩⟩
      · rw [«trim_double_underscores/1».eq_def]
        simp [word, extract, tail, trim]
      · have tag : integerSegment (.integer 24415) (.integer 16) 1 false =
            .ok (B [95,95]) := by rfl
        rw [«reference/1».eq_def]
        simp [matchInteger_byte, extract, tail, ref, tag, binarySegment_aligned,
          Except.bind, append_bytes]
    · refine ⟨[], b :: c :: rest, rfl, ?_, ?_, pair, .inl rfl⟩
      · rw [«trim_double_underscores/1».eq_def]
        simp [word, extract, tail]
        have bound := c.toNat_lt
        split <;> first | rfl | (simp at * <;> omega)
      · rw [«reference/1».eq_def]
        simp [matchInteger_byte, extract, tail]
        repeat' first | rfl | split
        all_goals simp at * <;> omega

private theorem as_bytes (input : Term) (requires : «binary/1» input = .ok Term.true) :
    ∃ bs, input = B bs := by
  cases input <;> simp [«binary/1», «is_binary/1»] at requires
  rename_i bytes bits validBits
  by_cases aligned : bits = 0
  · subst bits
    obtain ⟨⟨bs⟩⟩ := bytes
    exact ⟨bs, rfl⟩
  · simp [aligned] at requires

private theorem parts (front suffix : Bytes)
    (trim : «trim_double_underscores/1» (B (front ++ suffix)) = .ok (B suffix)) :
    «split_double_underscores/1» (B (front ++ suffix)) = .ok (.tuple #[B front, B suffix]) := by
  simp [«split_double_underscores/1», trim, «byte_size/1», ByteArray.size, part]

theorem exact (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «exact/1» input = .ok Term.true := by
  obtain ⟨bs, rfl⟩ := as_bytes input requires
  obtain ⟨front, suffix, rfl, trim, ref, _⟩ := decompose bs
  simp [«exact/1», parts front suffix trim, ref, «=:=/2»]

theorem progress (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «progress/1» input = .ok Term.true := by
  obtain ⟨bs, rfl⟩ := as_bytes input requires
  obtain ⟨front, suffix, rfl, trim, _, clean, _⟩ := decompose bs
  simp [«progress/1», parts front suffix trim, binarySegment_aligned, Except.bind,
    append_bytes, «=:=/2»]
  match suffix with
  | [] => simp [short [] (by decide), extract]
  | [b] => simp [short [b] (by simp), extract]
  | b :: c :: rest =>
    simp [word, tail, extract]
    have bound := c.toNat_lt
    simp only [Clean] at clean
    split <;> first | rfl | (simp at * <;> omega)

private abbrev I (n : Nat) : Term := .integer n
private def lower (b : UInt8) : UInt8 := if 65 ≤ b.toNat ∧ b.toNat ≤ 90 then b + 32 else b

private theorem down (b : UInt8) :
    «to_lower_char/1» (I b.toNat) = .ok (I (lower b).toNat) := by
  simp [«to_lower_char/1», I, lower]
  repeat' first | rfl | split | omega
  all_goals simp [UInt8.toNat_add] <;> omega

private def Bounded (n : Nat) (value : Except Lynx.Exception Term) :=
  ∃ out : Bytes, value = .ok (B out) ∧ out.length ≤ n

-- Irrespective of the guard selected, a normal branch consumes one or
-- two bytes and extends the accumulator by at most twice that amount.
-- Require the guard itself to return, so exhaustion cannot count as a branch.
private theorem guarded {n : Nat} {test : Except Lynx.Exception Term}
    {yes no : Unit → Except Lynx.Exception Term} (safe : ∃ val, test = .ok val)
    (pass : Bounded n (yes ())) (fail : Bounded n (no ())) :
    Bounded n (Lynx.Except.guard test yes no) := by
  obtain ⟨val, rfl⟩ := safe
  rw [Lynx.Except.guard_ok]
  split <;> assumption

private theorem extend {n m : Nat} {result : Except Lynx.Exception Term}
    (h : Bounded n result) (le : n ≤ m) : Bounded m result := by
  obtain ⟨bytes, value, bound⟩ := h
  exact ⟨bytes, value, by omega⟩

private theorem bounded (bs : Bytes) (prev : UInt8) (acc : Bytes) :
    Bounded (acc.length + 2 * bs.length) («do_underscore/3» (B bs) (I prev.toNat) (B acc)) := by
  have us : integerSegment (.integer 95) (.integer 8) 1 false = .ok (B [95]) := by rfl
  have slash : integerSegment (.integer 47) (.integer 8) 1 false = .ok (B [47]) := by rfl
  match bs with
  | [] =>
    exact ⟨acc, by rw [«do_underscore/3».eq_def]; simp [matchEnd_byte_nil, matchInteger_byte_nil, extract], by simp⟩
  | [h] =>
    rw [«do_underscore/3».eq_def]
    simp [I, matchInteger_byte, matchInteger_byte_nil, extract, tail, matchEnd_byte_nil,
      down, binarySegment_aligned, us, slash, integerSegment_byte, Except.bind, append_bytes,
      -Lynx.Except.guard_eq]
    apply guarded
    · repeat' first | exact ⟨_,rfl⟩ | split
    · exact extend (bounded [] h (acc ++ [95, lower h])) (by simp)
    · split
      · exact ⟨acc ++ [47], rfl, by simp⟩
      · split <;> first | exact ⟨acc ++ [47], rfl, by simp⟩ | exact extend (bounded [] h (acc ++ [lower h])) (by simp)
  | b :: c :: rest =>
    rw [«do_underscore/3».eq_def]
    simp [I, matchInteger_byte, extract, tail, matchEnd_byte,
      down, binarySegment_aligned, us, slash, integerSegment_byte, Except.bind, append_bytes,
      -Lynx.Except.guard_eq]
    apply guarded
    · repeat' first | exact ⟨_,rfl⟩ | split
    · exact extend (bounded rest c (acc ++ [95, lower b, c])) (by simp; omega)
    · apply guarded
      · repeat' first | exact ⟨_,rfl⟩ | split
      · exact extend (bounded (c :: rest) b (acc ++ [95, lower b])) (by simp; omega)
      · split
        · exact extend (bounded rest c (acc ++ [47, lower c])) (by simp; omega)
        · split <;> exact extend (bounded (c :: rest) b (acc ++ [lower b])) (by simp; omega)
termination_by bs.length

private theorem underscore (bs : Bytes) : Bounded (2 * bs.length) («underscore/1» (B bs)) := by
  cases bs with
  | nil =>
    exact ⟨[], by simp [«underscore/1», matchEnd_byte_nil, matchInteger_byte_nil, extract], by simp⟩
  | cons b bs =>
    simp [«underscore/1», matchInteger_byte, extract, tail, down, integerSegment_byte]
    exact extend (bounded bs b [lower b]) (by simp; omega)

open Elixir.Absinthe.Adapter.LanguageConventions

-- The only recursive case of the adapter requires two leading underscores.
-- On a clean suffix it reduces directly to the bounded scanner above.
private theorem direct (bs : Bytes) (clean : Clean bs) :
    «to_internal_name/2» (B bs) (.atom "field") = «underscore/1» (B bs) := by
  rw [«to_internal_name/2».eq_def]
  match bs with
  | [] => simp [short [] (by decide), extract]
  | [b] => simp [short [b] (by simp), extract]
  | b :: c :: rest =>
    simp [word, tail, extract]
    have bound := c.toNat_lt
    simp only [Clean] at clean
    split <;> first | rfl | (simp at * <;> omega)

-- Even with partial_fixpoint on the adapter, this is an unconditional
-- normal return for every binary, not a claim conditional on termination.
theorem converted (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «converted/1» input = .ok Term.true := by
  obtain ⟨bs, rfl⟩ := as_bytes input requires
  obtain ⟨front, suffix, rfl, trim, _, clean, leading⟩ := decompose bs
  obtain ⟨out, converted, bound⟩ := underscore suffix
  have sp := parts front suffix trim
  have call : «to_internal_name/2» (B (front ++ suffix)) (.atom "field") =
      .ok (B (front ++ out)) := by
    rcases leading with rfl | ⟨xs, rfl⟩
    · simpa [direct suffix clean] using converted
    · rw [«to_internal_name/2».eq_def]
      simp at sp
      simp [word, tail, extract, sp, direct suffix clean, converted, binarySegment_aligned,
        Except.bind, append_bytes]
  simp [«converted/1», sp, call, converted, binarySegment_aligned, Except.bind, append_bytes,
    «=:=/2», «byte_size/1», ByteArray.size]
  omega

end PrefixProof
