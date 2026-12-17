module

public import Elixir.Pilot.Escape

@[expose] public section

namespace EscapeProof
open Lynx
open Term.Bitstring
open Elixir.Pilot.Escape
open Elixir.Plug.HTML
open Erlang.erlang

set_option maxRecDepth 4096
set_option maxHeartbeats 2000000

private abbrev Bytes := List UInt8
private abbrev B (bs : Bytes) : Term :=
  .bitstring ⟨bs.toArray⟩ 0 (valid_aligned _)
private abbrev I (n : Nat) : Term := .integer n
private abbrev flat (value : Term) (bs : Bytes) : Prop :=
  «iolist_to_binary/1» value = .ok (B bs)

private theorem tail1 (bs : Bytes) : matchTail (B bs) (.atom "all") 1 := by
  simp [matchTail, bitSize, Nat.mod_one]

private theorem tail8 (bs : Bytes) : matchTail (B bs) (.atom "all") 8 := by
  simp [matchTail, bitSize]
  split <;> omega

private theorem join {left right : Term} {a b : Bytes} (hl : flat left a) (hr : flat right b) :
    flat (.cons left right) (a ++ b) := by
  have h := iolist_to_binary_join left right _ _ hl hr
  unfold flat
  rw [h]
  have e : (⟨a.toArray⟩ : ByteArray) ++ ⟨b.toArray⟩ = ⟨(a ++ b).toArray⟩ := by
    simp [ByteArray.ext_iff]
  simp only [e, B]

private theorem binary (bs : Bytes) : flat (B bs) bs := iolist_to_binary_binary _

private theorem part (pre chunk rest : Bytes) :
    «binary_part/3» (B (pre ++ chunk ++ rest)) (I pre.length) (I chunk.length) =
      .ok (B chunk) := by
  have neg : ¬ ((chunk.length : Int) < 0) := by omega
  have sz : (⟨(pre ++ chunk ++ rest).toArray⟩ : ByteArray).size =
      pre.length + chunk.length + rest.length := by simp [ByteArray.size, Nat.add_assoc]
  simp only [«binary_part/3», B, I, neg, ↓reduceIte, sz]
  rw [ite_eq_left (by omega)]
  simp only [← Int.natCast_add, Int.toNat_natCast]
  have e : (⟨(pre ++ chunk ++ rest).toArray⟩ : ByteArray).extract pre.length
      (pre.length + chunk.length) = ⟨chunk.toArray⟩ := by
    simp [ByteArray.ext_iff]
  simp only [e]

-- A single substitution, shared by the two scanner states and the independent reference.
private def entity (n : Int) : Option Bytes :=
  if n = 60 then some [38, 108, 116, 59]
  else if n = 62 then some [38, 103, 116, 59]
  else if n = 38 then some [38, 97, 109, 112, 59]
  else if n = 34 then some [38, 113, 117, 111, 116, 59]
  else if n = 39 then some [38, 35, 51, 57, 59]
  else none

private def escaped (b : UInt8) : Bytes := (entity b.toNat).getD [b]

private theorem replace (b : UInt8) :
    «replacement/1» (I b.toNat) = .ok (B (escaped b)) := by
  simp only [«replacement/1», I, escaped, entity]
  repeat' first | rfl | (apply integerSegment_byte) | split
  all_goals simp at * <;> omega

private theorem reference (bs : Bytes) :
    «expected/1» (B bs) = .ok (B (bs.flatMap escaped)) := by
  induction bs with
  | nil => simp [«expected/1», matchEnd_byte_nil]
  | cons b bs ih =>
    rw [«expected/1».eq_def]
    simp [matchEnd_byte, matchInteger_byte, extract, tail8, replace, ih, binarySegment_aligned,
      Except.bind, append_bytes]

private abbrev next (bs pre : Bytes) (acc : Term) :=
  «to_iodata/4» (B bs) (I pre.length) (B (pre ++ bs)) acc

private abbrev pending (bs pre chunk : Bytes) (acc : Term) :=
  «to_iodata/5» (B bs) (I pre.length) (B (pre ++ chunk ++ bs)) acc (I chunk.length)

private theorem next_step (b : UInt8) (bs pre : Bytes) (acc : Term) :
    next (b :: bs) pre acc =
    match entity b.toNat with
    | some bytes => next bs (pre ++ [b]) (.cons acc (B bytes))
    | none => pending bs pre [b] acc := by
  unfold next pending
  rw [«to_iodata/4».eq_def]
  simp [matchInteger_byte, extract, tail1, I, entity]
  repeat' first | rfl | split
  all_goals simp_all [B]

private theorem pending_step (b : UInt8) (bs pre chunk : Bytes) (acc : Term) :
    pending (b :: bs) pre chunk acc =
    match entity b.toNat with
    | some bytes => next bs (pre ++ chunk ++ [b]) (.cons acc (.cons (B chunk) (B bytes)))
    | none => pending bs pre (chunk ++ [b]) acc := by
  unfold next pending
  rw [«to_iodata/5».eq_def]
  simp only [matchInteger_byte, extract, tail1, part]
  simp [I, entity, Int.add_assoc]
  repeat' first | rfl | split
  all_goals simp_all [B]

private def yields (out : Except Lynx.Exception Term) (bytes : Bytes) : Prop :=
  ∃ value, out = .ok value ∧ flat value bytes

private theorem next_nil (pre : Bytes) (acc : Term) :
    next [] pre acc = .ok acc := by
  unfold next
  rw [«to_iodata/4».eq_def]
  simp only [matchEnd_byte_nil, matchInteger_byte_nil, extract]
  rfl

private theorem pending_nil (pre chunk written : Bytes) (acc : Term) (h : flat acc written)
    (start : pre = [] → written = []) :
    yields (pending [] pre chunk acc) (written ++ chunk) := by
  unfold pending
  rw [«to_iodata/5».eq_def]
  simp only [matchEnd_byte_nil, matchInteger_byte_nil, extract, part]
  cases pre with
  | nil =>
    rw [start rfl]
    exact ⟨B chunk, by simp [I], binary _⟩
  | cons b bs =>
    refine ⟨.cons acc (B chunk), ?_, join h (binary _)⟩
    simp [I]
    split
    · rename_i eq
      simp at eq
      omega
    · rfl

-- State 4 starts at a chunk boundary. State 5 has a pending run of ordinary
-- bytes. With no previously consumed prefix the fast path returns the input.
private theorem scanner (bs : Bytes) :
    (∀ pre written acc, flat acc written → (pre = [] → written = []) →
      yields (next bs pre acc) (written ++ bs.flatMap escaped)) ∧
    (∀ pre chunk written acc, flat acc written → (pre = [] → written = []) →
      yields (pending bs pre chunk acc) (written ++ chunk ++ bs.flatMap escaped)) := by
  induction bs with
  | nil =>
    constructor
    · intro pre written acc h _
      simp only [next_nil, List.flatMap_nil, List.append_nil]
      exact ⟨acc, rfl, h⟩
    · intro pre chunk written acc h start
      simpa using pending_nil pre chunk written acc h start
  | cons b bs ih =>
    constructor
    · intro pre written acc h start
      rw [next_step, List.flatMap_cons]
      cases e : entity b.toNat with
      | some bytes =>
        simpa [escaped, e, List.append_assoc] using
          ih.1 (pre ++ [b]) _ _ (join h (binary bytes)) (by simp)
      | none =>
        simpa [escaped, e, List.append_assoc] using
          ih.2 pre [b] _ _ h start
    · intro pre chunk written acc h start
      rw [pending_step, List.flatMap_cons]
      cases e : entity b.toNat with
      | some bytes =>
        simpa [escaped, e, List.append_assoc] using
          ih.1 (pre ++ chunk ++ [b]) _ _ (join h (join (binary chunk) (binary bytes))) (by simp)
      | none =>
        simpa [escaped, e, List.append_assoc] using
          ih.2 pre (chunk ++ [b]) _ _ h start

private theorem scan (bs : Bytes) :
    «html_escape/1» (B bs) = .ok (B (bs.flatMap escaped)) ∧
    yields («html_escape_to_iodata/1» (B bs)) (bs.flatMap escaped) := by
  obtain ⟨result, ran, flattened⟩ :=
    (scanner bs).1 [] [] .nil iolist_to_binary_nil (by simp)
  have h : «to_iodata/4» (B bs) (.integer 0) (B bs) .nil = .ok result := ran
  have io : «iolist_to_binary/1» result = .ok (B (bs.flatMap escaped)) := flattened
  constructor
  · simp [«html_escape/1», h, io]
  · exact ⟨result, h, io⟩

private theorem as_bytes (input : Term) (h : «is_binary/1» input = .ok Term.true) :
    ∃ bs, input = B bs := by
  cases input <;> simp [«is_binary/1»] at h
  rename_i bytes bits validBits
  by_cases aligned : bits = 0
  · subst bits
    obtain ⟨⟨bs⟩⟩ := bytes
    exact ⟨bs, rfl⟩
  · simp [aligned] at h

private theorem agrees (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «string_exact/1» input = .ok Term.true ∧ «iodata_exact/1» input = .ok Term.true := by
  obtain ⟨bs, rfl⟩ := as_bytes input requires
  obtain ⟨string, result, ran, flattened⟩ := scan bs
  unfold flat at flattened
  simp [«string_exact/1», «iodata_exact/1», string, ran, flattened, reference, «=:=/2»]

theorem string_exact (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «string_exact/1» input = .ok Term.true := (agrees input requires).1

theorem iodata_exact (input : Term) (requires : «binary/1» input = .ok Term.true) :
    «iodata_exact/1» input = .ok Term.true := (agrees input requires).2

-- Composition control for three independent bytestrings and two fixed tags.
theorem highlight_exact (left selected right : Term)
    (requires : «segments/3» left selected right = .ok Term.true) :
    «highlight_exact/3» left selected right = .ok Term.true := by
  simp only [«segments/3», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨l, rfl⟩ := as_bytes left requires.1.1
  obtain ⟨m, rfl⟩ := as_bytes selected requires.1.2
  obtain ⟨r, rfl⟩ := as_bytes right requires.2
  have tag : integerSegment (.integer 66440483990334) (.integer 48) 1 false =
      .ok (B [60,109,97,114,107,62]) := by rfl
  have closeTag : integerSegment (.integer 16940645435468606) (.integer 56) 1 false =
      .ok (B [60,47,109,97,114,107,62]) := by rfl
  simp [«highlight_exact/3», «highlight/3», (scan l).1, (scan m).1, (scan r).1, reference,
    tag, closeTag, binarySegment_aligned, Except.bind, append_bytes, «=:=/2»]

end EscapeProof
