# Draft for josevalim/lynx

**Proof export feature request with a [tested patch](comparator-exports.patch)**

Prepared 17 December 2026. This proposal and the separate [binary lemma proposal](binary-lemmas.md) are local drafts. Both patches target [Lynx 1a12566](https://github.com/josevalim/lynx/tree/1a12566b4b4ba9441326123e22e107829ea54687) in separate development checkouts. The patch context comes from that project under its [Apache 2.0 license](LICENSE.lynx). No upstream issue or PR was posted.

A search of [issues](https://github.com/josevalim/lynx/issues?q=is%3Aissue+comparator) and [pull requests](https://github.com/josevalim/lynx/pulls?q=is%3Apr+comparator) for `comparator`, `semiOutParam` and `leanexport` did not turn up an existing request for this option. Recheck before posting.

## Intended use

A maintainer wants to compare a trusted statement with a separately produced proof using the corresponding Lean toolchain. Lynx documents [ordinary export replay with Lake](https://github.com/josevalim/lynx/blob/v0.4.0/lib/lynx.ex). That path works. Could Lynx document how to obtain a suitable challenge export, or support the additional roots as an opt-in feature?

## Minimal reproduction

[comparator.exs](comparator.exs) uses public `Lynx.verify/3` and a single law about `x === x`. It does not load Pudding or any application under test. From a project with the locked [Lynx 0.4.0](https://hex.pm/packages/lynx/0.4.0) dependency compiled in dev, run the first three commands. Use the same output files on a Linux host with bubblewrap and the matching Lean toolchain for the last two commands. If submitting this report, attach the script and adjust its path accordingly.

```sh
export LEAN_NUM_THREADS=2 LYNX_JOBS=2
out=$(mktemp -d)/probe
elixir -pa _build/dev/lib/lynx/ebin proof/pilot/upstream/comparator.exs "$out"
lake check --paranoid --from-export "$out/identity.ndjson"
lake comparator --config "$out/comparator.json" \
  --challenge-from-export "$out/identity.ndjson" \
  --solution-from-export "$out/identity.ndjson"
```

Reproduced with Elixir 1.20.2, OTP 29.0.2, ERTS 17.0.2, Lean 4.36.0 commit `611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9` and Lake `5.0.0-src+611c117`. Generation used macOS ARM64. Checking used Linux ARM64, bubblewrap 0.9.0 and the ordinary Lake sandbox. The two comparator inputs had identical SHA-256 `4233511c8691e9fa1018f6a6821a94c6e75f1cdf05a08dca8c1cdeb6946ed2af`.

* Observed `Lynx.verify/3` report success, no cache, exactly `identity/1`. All six `lake check` kernels accept. The axioms were `propext`, `Classical.choice` and `Quot.sound`.
* Comparator exits 1 with `error: Const not found in challenge 'semiOutParam'`. Self-comparison is only an interoperability probe. Real policy review needs a separately trusted challenge.
* Desired behavior in a comparator-compatible mode is a successful comparison and independent replay of this honest pair, and rejection of a solution with a changed theorem statement.

## Ownership and proposed change

[Lynx's exporter](https://github.com/josevalim/lynx/blob/v0.4.0/Lean/Lynx/Runner/Command.lean#L885-L910) selects safe declarations in the requested modules and uses `leanexport` to follow dependencies. [Lake 4.36.0's comparator](https://github.com/leanprover/lean4/blob/v4.36.0/src/lake/Lake/CLI/Check.lean#L474-L527) additionally requires a toolchain-specific set of primitive targets, including `semiOutParam`, for comparison. [The comparison](https://github.com/leanprover/lean4/blob/v4.36.0/src/lake/Lake/Check/Compare.lean) looks up these declarations on **both** sides. The dependency closure of an ordinary law may omit some of these primitives. This looks like an interface difference. It does not indicate a bad theorem or failure of the documented replay path.

The [proposed change](comparator-exports.patch) adds `export: {:comparator, path}` to `Lynx.verify/3`. The runner asks the bundled `leanexport` to include the primitive targets, quotient declarations and standard axioms alongside the usual declarations. The names are specific to this toolchain. Revisit them whenever Lean changes. This does not grant a proof permission to use any additional axioms. The comparator uses the challenge owner's explicit list. The export still requires every file to verify and rejects native trust. A plain path keeps the existing export behavior.

## Check the proposal

In a clean disposable clone of Lynx at the revision above, set `proposals` to the absolute path of this directory. Do not apply the patch to an installed dependency.

```sh
export LEAN_NUM_THREADS=2 LYNX_JOBS=2 MIX_ENV=test
git apply --check "$proposals/comparator-exports.patch"
git apply "$proposals/comparator-exports.patch"
mix format --check-formatted
(cd Lean && lake build --wfail && lake test --wfail && lake build --wfail LynxEquivariant)
mix test --warnings-as-errors
out=$(mktemp -d)/probe
elixir -pa _build/test/lib/lynx/ebin "$proposals/comparator.exs" "$out" --proposal
```

On Linux with the same pinned toolchain and working bubblewrap, use these files as follows. Keep the trusted configuration and challenge separate from any proposed solution. The final command **must fail** specifically on a mismatched statement for `identity/1`. A checker startup failure does not count.

```sh
cd "$out"
lake check --paranoid --from-export changed.ndjson
lake comparator --paranoid --config comparator.json \
  --challenge-from-export challenge.ndjson --solution-from-export challenge.ndjson
lake comparator --paranoid --config comparator.json \
  --challenge-from-export challenge.ndjson --solution-from-export alternative.ndjson
lake comparator --paranoid --config comparator.json \
  --challenge-from-export challenge.ndjson --solution-from-export changed.ndjson
```

The Lean builds and tests passed. The Elixir suite passed 217 checks including six laws and the new request. Native trust was rejected in both modes. The ordinary identity export matched stock 0.4.0 byte for byte, before and after patching the development checkout. The other three exports had distinct hashes. The self-comparison and alternate proof passed all six kernels. A separately valid law that assumes `holds/1` kept its name and passed ordinary replay, but comparison rejected the change to the statement.

## Test on a release example

I also checked the [three laws for Absinthe 1.14.2](../absinthe/plan.json). The results below concern this scratch checkout only.

1. In three fresh directories, stage the identical `beam` and `postlude` directories, `predicates.ex`, `checks.exs` and `plan.json` from the Absinthe direct run. Use a copy of [the direct script](../../../priv/review/direct.exs) in each, with `export: {:comparator, Path.expand("proof.ndjson")}`. Run `elixir -pa "$lynx/_build/test/lib/lynx/ebin" -pa "$PWD/beam" direct.exs` in each directory. Here `lynx` is the absolute path of the patched clone. Prepare the requests as follows before invoking the script.
2. The challenge uses the original three requests. For the alternative, replace only the proof of `converted/1` in the request with `"exact Eq.trans (PrefixProof.converted input requires) rfl"`. For the negative control, start with the original again and set `requires: :converted, proof: "exact requires"` for that same law. This deliberately assumes the result. The negative control is never eligible evidence.
3. Compare the three exports using the Linux commands above, with the corresponding filenames. Set both modules in the configuration to `Elixir.Pilot.Prefix._laws`, and include the three fully qualified theorems ending in `«exact/1»`, `«progress/1»` and `«converted/1»`. Keep the same three permitted axioms.

Only the generated law source differed between arms. The repeated original and alternative both passed the comparator with all six kernels. Ordinary checking accepted the circular statement. Comparison rejected it at `Elixir.Pilot.Prefix._laws.«converted/1»`. See the [recorded checks](../evidence/2026-12-17/upstream.txt).

I can turn this proposal into a PR if the opt-in API is welcome. No released backend was patched. The shipped pilot still compares freshly elaborated types and reproduces the export before ordinary replay. Independent challenge matching on stock Lynx exports remains blocked. The extension would still require a separately trusted challenge and configuration, pinned toolchain, review of relevant definitions and fresh requalification.
