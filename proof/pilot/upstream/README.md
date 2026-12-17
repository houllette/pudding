# Draft for josevalim/lynx

**Feature request · Document or offer exports suitable for Lake's challenge comparator**

Prepared 17 December 2026. This is a local draft. A search of [issues](https://github.com/josevalim/lynx/issues?q=is%3Aissue+comparator) and [pull requests](https://github.com/josevalim/lynx/pulls?q=is%3Apr+comparator) for `comparator`, `semiOutParam` and `leanexport` did not turn up an existing request for this option. Recheck before posting.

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

## Ownership and possible change

[Lynx's exporter](https://github.com/josevalim/lynx/blob/v0.4.0/Lean/Lynx/Runner/Command.lean#L885-L910) selects safe declarations in the requested modules and uses `leanexport` to follow dependencies. [Lake 4.36.0's comparator](https://github.com/leanprover/lean4/blob/v4.36.0/src/lake/Lake/CLI/Check.lean#L474-L527) additionally requires a toolchain-specific set of primitive targets, including `semiOutParam`, for comparison. A correct ordinary closure need not include every such primitive. This looks like an interface difference. It does not indicate a bad theorem or failure of the documented replay path.

The smallest change could be guidance on building an appropriate challenge with public APIs. If a feature is welcome, I can draft a PR for an opt-in export mode that adds the complete required roots for the supported toolchain, retaining ordinary export behavior and the current trust policy. Test the small identical pair and a changed statement, keep the no-native-proof rule, verify the exact axiom set and repeat both commands on Linux. Changing Lean versions should trigger new compatibility checks.

Until then, treating arbitrary Lynx exports as Lake comparator challenges remains blocked. The pilot compares the types in freshly elaborated local modules and separately reproduces and checks the exact export. It makes no claim of independently matching a received export against an external challenge. No export, translation or installed dependency was modified to make this pass.
