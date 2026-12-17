# Reviewing direct Lynx security proofs

Start with [Plug and Lynx alone](#use-lynx-directly) or [add the Pudding review](../../README.md#try-a-local-review). The [decision and results](HANDOFF.md) and the [public advisory study](advisories/README.md) explain which checks helped.

A useful review has three separate questions.

1. Does the proposed statement express the policy its owner intended, with the right inputs and exclusions?
2. Did Lynx prove that exact statement for the selected compiled implementation, under the recorded premises?
3. Can another run reproduce the export and can the independent kernels check those bytes?

Only a reviewer can answer the first. This pilot helps with the other two in a **trusted precompiled Mix project**. A green run is an observation about the model. The product outcome stays `unknown`. No proposed change can grant itself a receipt.

## Set up the proof host

Use a trusted checkout with Git, curl, GNU `timeout` and `sha256sum` on `PATH`. Install the Erlang and Elixir pair in [`.tool-versions`](../../.tool-versions) and the Lean distribution in [`lean-toolchain`](../../lean-toolchain), including Lake, before building. A version manager such as mise should be active for the whole shell. Use a clean build at its original location. Lynx resolves its model relative to the source path recorded when it compiled.

From the repository root, start a fresh run. Keep the same working directory and environment for the subsequent commands.

```sh
export MIX_ENV=dev LEAN_NUM_THREADS=2 LYNX_JOBS=2
mkdir -p tmp
run=$(mktemp -d "$PWD/tmp/pilot.XXXXXX")
mix deps.get --check-locked
mix compile --warnings-as-errors
```

## Use Lynx directly

For a first proof, use the [Plug text policy](plug/predicates.ex). It specifies how five bytes change and requires every other byte to survive. Read the [plan](plug/plan.json), its assumptions and exclusions and the [proof](plug/postlude/EscapeProof.lean) before accepting a pin. No Absinthe download, archive fixture or container is needed for this step.

These steps also work from a separate project with **no Pudding dependency**. For Plug it needs a compiled Lynx 0.4.0 and Plug 1.20.6 with its normal dependencies, the same BEAM and Lean toolchain and a local lock. Set `pilot` to the absolute path of the trusted scripts if using another host. Keep the checkout's relative layout for `priv/review`. The archive example uses Pudding's executable policy and has its own host.

```sh
pilot="$PWD/proof/pilot"
plan="$pilot/plug/plan.json"
pin=ca0764f421f19a371b705a9d70a9fdb45106b429611615e837b1236b72bbca38
mix run --no-start --no-compile "$pilot/baseline.exs" "$plan" "$pin" "$run/direct"
mix run --no-start --no-compile "$pilot/guard.exs" "$plan" "$pin" "$run/direct/generated"
```

Expect `string_exact/1`, `iodata_exact/1` and `highlight_exact/3`. Inspect the statements in `$run/direct/generated/Elixir/Pilot/Escape/_laws.lean`. Save the printed baseline ID separately. For independent replay, follow the [Linux checker setup](#with-independent-replay), set `baseline_id` to the saved ID and run

```sh
mix run --no-start --no-compile "$pilot/baseline.exs" "$plan" "$pin" "$run/direct" "$baseline_id"
```

The [driver](../../priv/review/direct.exs) has no Pudding calls. It compiles or selects the predicates, checks the selected module identities, runs ordinary examples, resolves exported functions and invokes public [`Lynx.verify/3`](https://hexdocs.pm/lynx/0.4.0/Lynx.html#verify/3) with explicit kernel laws, fresh debug output, a postlude directory and export. The [baseline](baseline.exs) protects plan and input digests, selected BEAMs, driver, lock and export. The [extra guard](guard.exs) checks the Lynx source root and exact generated law file. It is deliberately sensitive to generated text changes, including proof edits. Inspect the generated laws before accepting new pins.

## Run the comparison

Start with the [proof host setup](#set-up-the-proof-host) above. The optional single Plug run can share the same fresh `$run` directory. The full comparison additionally needs the archive fixture and fixed release tarball.

```sh
(
  cd test/fixtures/projects/archive_path
  export MIX_ENV=prod
  mix deps.get --check-locked
  mix compile --warnings-as-errors
  mix run --no-compile qualification.exs
)
curl --fail --location --retry 2 https://repo.hex.pm/tarballs/absinthe-1.14.2.tar \
  -o "$run/absinthe.tar"
```

The [study build](absinthe/extract.exs) verifies the pinned SHA-256 before extracting any files. It compiles unmodified source from the fixed Hex package into a temporary directory, using the root dev build's existing NimbleParsec and Telemetry. This does not add a dependency. Keep a verified local copy of the tarball to run without the network.

### With independent replay

On Linux use the matching Lake, its checker tools and working bubblewrap with nested user namespaces. Leave `PUDDING_CHECK_IMAGE` unset. Alternatively, use an already built and trusted Linux Docker image. The tested ARM64 image comes from the [foundation bootstrap](../../docs/verification/foundation.md#rebuild-and-replay). Confirm the image ID against your own trusted build before use.

```sh
# Docker only
export PUDDING_CHECK_IMAGE="$(docker image inspect pudding-foundation:lean-4.36.0 --format '{{.Id}}')"
```

[The Docker path](../../priv/review/replay.sh) uses a local image ID, no pull, no network, a read-only filesystem and a read-only mount of the single export. The Docker host must be able to share the temporary files. The VM is trusted. The launcher permits the nested namespace operations needed by Lake's own sandbox. Do not use it on a shared runner with untrusted code. The preceding build, proof generation and Elixir scripts execute locally, outside this checker container.

```sh
elixir proof/pilot/run.exs "$run/trial" "$run/absinthe.tar" --independent
elixir proof/pilot/controls.exs "$run/trial" "$run/controls" --independent
```

With both drivers complete, compare the results to the [dated record](evidence/2026-12-17/README.md).

```sh
elixir proof/pilot/evidence/2026-12-17/compare.exs "$run/trial" "$run/controls"
```

Both output directories must be new. The controls create disposable project copies. Some child commands must fail for the test to pass. The driver checks the expected diagnostics and exits nonzero for an unexpected outcome. It never patches a generated translation or the frozen contract.

### Without independent replay

For a development run like the hosted regression job, omit `--independent` from **both** commands and choose new output directories. The proof, comparison, finite examples and control assertions still run. The summaries explicitly mark the skipped checks. A PR can change the proof, the runner and the expected pins together. Treat PR CI as regression testing only.

### What to inspect

| Relative path under `$run` | Contents |
| --- | --- |
| `trial/summary.json` | The shared export hash for each of five pairs, exact laws, sample counts, timings and any independent checks. The driver requires identical exports within each pair. |
| `trial/<case>/direct` | Direct inputs, generated Lean, report and export. |
| `trial/<case>/review.log` and `review/manifest.json` | Review JSON, replay command, metadata and object digests. The adjacent `replay.txt` gives one command including the host setup. The separate `replay.log` includes the kernel log when run. |
| `trial/study/inputs.json`, `directives.json` and `regressions.json` | Fixed release and selected source/BEAM digests, seven finite checks and call counts. |
| `trial/work.json` | Finite instrumented observations in a separate VM after the uninstrumented proofs. |
| `trial/diagnostic/summary.json` | Direct-only law, explicit cutoffs, protocol boundary and digest. See `checker.json` when replayed. |
| `controls/summary.json` | Negative controls and benign changes. Inspect `scope-review.log` and `refactored-review.log` for actual diffs. |

The [advisory selector](advisories/README.md#selection-and-attribution) runs separately. It consumes metadata only. The proof scripts have no advisory feed or automatic updater.

### Check the adapter equation

After the trial, run the [supplementary Absinthe proof](absinthe/depth.exs) using the same compiled inputs and a new output directory. This repeats the three name-conversion laws and adds a [tight bound on how many unfoldings determine the answer](advisories/README.md#how-much-recursion-can-affect-the-answer). The extra postlude is outside Pudding’s one-file plan format. It uses the public equation of the translated function.

```sh
elixir -pa _build/dev/lib/lynx/ebin proof/pilot/absinthe/depth.exs \
  "$run/trial" "$run/depth"
```

Inspect `depth/summary.json` for the supplementary theorem names and digests. In a full independent run use the checker environment above and include this seventh export in the comparison.

```sh
sh priv/review/replay.sh "$run/depth/proof.ndjson" >"$run/depth/checker.log" 2>&1
elixir proof/pilot/evidence/2026-12-17/compare.exs "$run/trial" "$run/controls" "$run/depth"
```

## Review a change

Save the previously reviewed bundle ID and all trusted pins outside the proposed change. The files [pins.sha256](pins.sha256) and [laws.sha256](laws.sha256) are starting points for this checkout. Recomputing them from a proposal confers no trust. Review changes to the host, scripts, models and policy before running them.

For Plug, run the following after a previous review in `$run/trial/plug/review`. Set `old_id` to its independently retained ID. Rebuild the host after a source change. For a new plan, inspect and pin it separately first.

```sh
plan=proof/pilot/plug/plan.json
pin=ca0764f421f19a371b705a9d70a9fdb45106b429611615e837b1236b72bbca38
mix pudding.review --plan "$plan" --pin "$pin" --out "$run/next" \
  --against "$run/trial/plug/review" --previous-id "$old_id"
```

Look at `policy` first. It includes the guard, postcondition, subject, informal expectation, translated predicate hashes, assumptions and exclusions. `build` covers tool and host changes. `changed_files` lists changed bundle inputs and outputs. Review the actual predicate and proof sources when their digests differ. A new declared target must occur directly in the translated postcondition. That syntactic check cannot establish that it matters to the result or that an English description is accurate.

The [recorded controls](evidence/2026-12-17/linux.json) give three examples of what to look for.

* **Same proof, different promise.** Adding “Email clients” to Plug’s exclusions changed only `plan.json` and `policy.exclusions`. Check whether the narrower scope is acceptable even though the export hash is unchanged.
* **Same policy, different proof.** The archive refactor kept `policy` empty in the diff. Six files changed, including the target BEAM, its translation, the proof source and the export. Review the [proof change](archive/refactor.patch) before accepting a new pin.
* **Wrong target.** A newly pinned plan named `html_escape_to_iodata/1` for `string_exact/1`. That predicate calls `html_escape/1`. Direct verification still succeeded, but Pudding refused the mismatch before producing a bundle.

Run the printed command using a separately saved bundle ID. For scripted use, both tasks accept `--json`. Check the exit status, the report and the [observation semantics](../../docs/verification/results.md). An unsupported plan, failed proof, stale build, missing checker or timeout cannot establish a violation or authorize a proof. Standard argument and build errors may occur before a report exists.

```sh
mix pudding.replay --plan "$plan" --pin "$pin" --bundle "$run/next" --id "$new_id"
```

Use the **same host** for both operations. Plug, Bandit and the synthetic budget use the root dev build. For archive use `MIX_ENV=prod` in `test/fixtures/projects/archive_path` and absolute plan and output paths. For the Absinthe study load the selected ebin in the Mix VM before either task. The comparison writes this setup to `replay.txt`. A standalone Mix task cannot infer this extra loader. For example, with the corresponding externally saved variables, use

```sh
mix do run --no-start --no-compile proof/pilot/absinthe/load.exs "$run/trial/study/ebin" + \
  pudding.replay --plan proof/pilot/absinthe/plan.json --pin "$absinthe_pin" \
  --bundle "$run/trial/absinthe/review" --id "$absinthe_id"
```

## Add a candidate

Use the [Bandit plan](bandit/plan.json) as a small example. Write an independent, executable specification, state the input domain and exclusions and add examples that exercise both sides of each boundary. Prove the obligation directly with Lynx first. Inspect the generated predicates, theorem types and assumptions. Preserve the source, checks, postlude and reviewed definition hashes with a new plan. The pilot accepts only the strict [version 1 schema](../../lib/pudding/plan.ex) and a bounded set of argument names. One Lean postlude file is allowed per plan. Each claim specifies one exported target and a distinct postcondition of the law's arity. An optional `partial_fixpoints` entry names an explicit target. The law must still establish the successful return.

The reviewer checks exact fresh report inventories, definition pins and elaborated theorem types under `Lynx.Term.Canonical` premises. The replay verifies the retained ID, compares against the current selected inputs, reproduces all captured files and metadata, then checks the exact export with six kernels and an explicit axiom list. It never imports a received compiled Lean module. See [the comparator experiment and upstream discussion](upstream/README.md) for the separate challenge-comparison limitation.

For upstream work, see the [tested proposal for two public byte lemmas](upstream/binary-lemmas.md). It was evaluated in a separate checkout. These scripts use the released API.

Only the original archive policy has an acceptance record. Its Lynx 0.4 binding remains a candidate, as do all other bindings. This tool trusts local code, dependencies, compiler output, debug information, Lynx translation, runtime models and the checker environment. It does not capture every build input, connect checkout source to deployed code, authenticate unsigned bundles, establish BEAM/model equivalence, or bound physical resources. Keep bundles local and protected. They contain source, BEAMs and proof material and may include private information. A changed toolchain, plan or build needs fresh verification.
