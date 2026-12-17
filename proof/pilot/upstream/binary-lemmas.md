# Draft for josevalim/lynx · Two lemmas for byte scanners

**Proof API request, with a [tested patch](binary-lemmas.patch).** Prepared locally on 17 December 2026. No report or PR has been submitted. The patch is for an independent checkout of [Lynx at 1a12566](https://github.com/josevalim/lynx/tree/1a12566b4b4ba9441326123e22e107829ea54687). The released Pudding examples neither apply nor import it.

## Why this belongs in Lynx

Across five scanner proofs I keep proving two facts. First, when the translated Erlang guard accepts an arbitrary term as a binary, I want to induct over its bytes. Second, when matching the remainder of a binary I want to know whether the default binary tail pattern accepts it. The same proof comes up in unrelated code including an HTML escaper, a field validator and a name converter.

Lynx already exposes [`matchTail_bits`, `matchInteger_byte` and `binarySegment_aligned`](https://github.com/josevalim/lynx/blob/1a12566b4b4ba9441326123e22e107829ea54687/Lean/Lynx/Term/Bitstring/Matching.lean). The first covers unit one, the second reads one byte and the last constructs a segment. The [binary guard equations](https://github.com/josevalim/lynx/blob/1a12566b4b4ba9441326123e22e107829ea54687/Lean/Lynx/Modules/Erlang/erlang/Guards.lean) simplify a known constructor. A caller with an arbitrary accepted term still needs to recover the byte list. These two files matched the sources in Hex 0.4.0 exactly.

The [issue search](https://github.com/josevalim/lynx/issues?q=is%3Aissue+%22matchTail%22) and [PR search](https://github.com/josevalim/lynx/pulls?q=is%3Apr+%22matchTail%22) included `matchTail`, `is_binary/1`, byte alignment and binary lemmas. I found related work on [packed splits](https://github.com/josevalim/lynx/pull/37) and [little-endian fields](https://github.com/josevalim/lynx/pull/38). I did not find an existing proposal for these statements. Recheck before filing.

## Smallest change

* `Erlang.erlang.«is_binary/1_eq_true»` characterizes exactly the successful guard by existence of a list of whole bytes representing the input. Use the forward direction to reduce a universal scanner law to list induction.
* `Lynx.Term.Bitstring.matchTail_binary` reduces a whole-remaining-input match at unit eight to the final-bit count being zero. It covers empty storage and partial final bytes. It is silent about explicit widths and other units.

The patch adds proofs and tests only. It leaves runtime definitions, translator, generated programs, trust, public executable functions and global simplification rules alone. The public-import test connects the guard to the tail check on every term. The axiom-audited regression shows that a successful first-byte read leaves a binary which also passes the tail check.

## Reproduce

Use Elixir 1.20.2, Erlang/OTP 29.0.2, ERTS 17.0.2 and Lean 4.36.0 commit `611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9`. Testing used macOS ARM64. Use a clean, separate Lynx clone at the revision above. Set `patch_file` to the absolute patch path. Never apply this to `deps/lynx`.

```sh
export LEAN_NUM_THREADS=2 LYNX_JOBS=2
probe="$(mktemp -d)/Probe.lean"
cat >"$probe" <<'LEAN'
import Lynx
import Lynx.Modules.Erlang.erlang
#check Erlang.erlang.«is_binary/1_eq_true»
#check Lynx.Term.Bitstring.matchTail_binary
LEAN
(cd Lean && lake build --wfail && lake env lean "$probe")
```

The unmodified checkout and published 0.4.0 lack these declarations. The diagnostics are `Unknown constant` or `Unknown identifier`. This is a request for convenience lemmas. The underlying theorems are provable today. In the same checkout run

```sh
git apply --check "$patch_file"
git apply "$patch_file"
(cd Lean && lake build --wfail && lake env lean "$probe" && lake test --wfail && lake build --wfail LynxEquivariant)
MIX_ENV=test mix test --warnings-as-errors
```

The patched Lean builds and tests passed, including the public interface and axiom checks. The Elixir suite passed 216 checks, comprising six laws and 210 tests. The proposed lemmas use only `propext`, `Quot.sound` and `Classical.choice`. I can prepare a PR if these signatures fit the intended API.

## Consumer experiment

In disposable copies of the five handwritten postludes, remove the local eight-bit tail lemma and use `matchTail_binary` in the corresponding simplifications. Where a proof previously split all term constructors to recover the input bytes, use

```lean
obtain ⟨bs, rfl⟩ := (Erlang.erlang.«is_binary/1_eq_true» (input := input)).mp requires
```

The five proof files went from 876 to 815 lines in total, including blank lines. All eleven laws checked on the original selected BEAMs with the proposed interface. The generated law and implementation sources compared byte-for-byte equal to the runs with the published release. Only the postlude modules differed. The exports changed as expected. All five new exports passed [six-kernel replay](../evidence/2026-12-17/upstream.txt) with the same three axioms.

These are separate experiments. No original proof, acceptance record or locked backend was replaced. A published version would need a new pin, proof review, independent verification and fresh evidence before adoption.
