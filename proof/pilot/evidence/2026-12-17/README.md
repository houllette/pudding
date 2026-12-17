# Qualification record for 17 December 2026

This record supports the [pilot decision](../../HANDOFF.md). It covers the released backend and two **separate** proposed changes to Lynx. These are local development results. No receipt or new policy approval is present.

## Inspect or repeat the runs

Use the [run guide](../../README.md) with `--independent` for both commands. Review the [advisory selection](../../advisories/README.md#selection-and-attribution) separately. The pinned snapshot's first ten nonwithdrawn Hex records by publication agreed exactly with the ten selected distinct CVEs. The examples were developed on these records. They cannot serve as a holdout.

| Record | Contents |
| --- | --- |
| [Linux](linux.json) | Five pairs, the direct-only diagnostic, build and input hashes, all control outcomes, target-label substitutions, finite observations and timing totals. |
| [Kernel logs](linux-checks.txt) | The five export checks, the direct-only check and four controls. For a pair both routes had to agree on the export digest and checker results. One copy per pair is shown. |
| [Adapter equation](depth.json), [Linux log](depth-linux-checks.txt) and [macOS host log](depth-checks.txt) | The extra direct-only export, theorem names and source digests. The host results agreed. Both logs retain the differing time reported by lean4lean. |
| [macOS](macos.json) | Second host's times, locally retained IDs, exports, build and BEAM hashes. Checking used the same Linux image. |
| [Consumers](consumers.txt) | A policy-only host, a proof host using the unpacked Hex package, a direct Plug host and earlier proof recipes. |
| [Upstream experiments](upstream.txt) | Two comparator studies on one checkout and five replays with proposed public lemmas on another. Neither patch is a dependency. |

After both drivers and the [supplementary check](../../README.md#check-the-adapter-equation) finish, compare a complete run to this snapshot from the repository root with the compiled dev build on disk.

```sh
elixir proof/pilot/evidence/2026-12-17/compare.exs "$run/trial" "$run/controls" "$run/depth"
```

The [comparison script](compare.exs) checks the law and case inventories, local review objects, saved checker results, actual direct export bytes, study input files, sample counts, call counts and control summaries. It rejects a run that skipped independent checks. Omitting the third argument compares only the original six exports and associated controls. It ignores machine-specific build IDs and elapsed times. This is a historical regression check on trusted results. It does not run Lean or authenticate the logs. I tested a CI-only run, a log missing one checker verdict and a summary missing one adapter theorem name. The comparison rejected each case. Reproduce on the original toolchain before interpreting a difference.

Only input digests, observations and logs are retained here. Local absolute export paths in ordinary logs are replaced by `proof.ndjson` and axiom names sorted. The comparator logs have relative paths. Bundle IDs identify particular builds and need not match another machine. Keep the actual local artifacts and externally recorded pins for a review. These summaries are insufficient to recheck a proof.

## Sources and environments

The code for the released-backend run is at `48e7f8bd2e324edd9f88c09fd7c81df3d4c7971b`. To identify the 112 files used in the offline Linux run, the following Git archive gave SHA-256 `99b92f3cb33cdc6d08709be09842f33ae676b8ec2cc3ff8b691971d2c0e3fcd9` locally. Compare Git contents directly if a different archiver produces a different container file. The upstream studies below used their own checkouts and commands. Documentation and summaries added later are outside this archive.

```sh
git archive --format=tar 48e7f8bd2e324edd9f88c09fd7c81df3d4c7971b -- \
  lib priv/review proof/pilot proof/validator/contract proof/validator/postlude \
  test mix.exs mix.lock .tool-versions lean-toolchain .credo.exs .formatter.exs \
  | sha256sum
```

* Both proof hosts used Elixir 1.20.2, Erlang/OTP 29.0.2, ERTS 17.0.2, Lynx 0.4.0 and Lean 4.36.0 at `611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9`. The Linux checks used Lake `5.0.0-src+611c117` and bubblewrap 0.9.0.
* Linux ARM64 ran in the local [foundation image](../../../../docs/verification/foundation.md#rebuild-and-replay) with ID `sha256:d61ceda00c56ff493fb1ee8825b92cb356cdeec231b7e8445e14ee40401a9b6f`. I verified 41 package archives against the outer hashes in `mix.lock` and staged the package contents, Hex metadata, Rebar and the independently pinned [Absinthe archive](https://hex.pm/packages/absinthe/1.14.2). No existing build directory was staged. The image supplied the BEAM and Lean toolchains and offline Hex cache. This exercise trusts the build environment. The locked audit dependency `yamerl` 0.10.0 emitted OTP 29 deprecation warnings for `catch` during its own compilation. No warning was suppressed. Pudding compiled with warnings as errors.
* The full Linux job used a read-only container with an init process, no network, no capabilities, four CPUs, 6 GiB of memory and 384 processes. Only staged inputs, temporary filesystems and fresh output were mounted. Nested user namespaces were enabled for the Lake sandbox. It compiled and tested the library and production consumers, then ran the paired examples, study, controls and supplementary proof. Lake checked the exports inside the Linux container. The run lasted from 2026-12-17T19:33:21Z to 2026-12-17T19:50:00Z.
* A separate macOS ARM64 run used the local Mix builds. The checker received just the selected export in the Linux image with a read-only mount, two CPUs and 6 GiB of memory. The timings include those container launches. The [checker script](../../../../priv/review/replay.sh) records the isolation settings in code.

## What matched

For all five pairs, the direct script and Pudding produced byte-identical exports on both hosts. The direct-only integer diagnostic also matched across hosts. All six positive exports were accepted by Lean paranoid, lean4lean, nanoda, con-leche, con-ron and Lean default. The reported axiom set in each case was `Classical.choice`, `Quot.sound` and `propext`.

The 14 control outcomes, non-BEAM objects, release source hashes, all finite case counts and measured work agreed. All three clean Linux runs also had identical bundle IDs on the five pairs. The different host builds have different identities. Equality of exports does not permit reusing evidence across builds. Two controls deliberately proved weaker statements than the policy required. They are excluded from the count of security laws.

The [supplementary export](depth.json) contains `PrefixDepth.unfoldOnce`, `PrefixDepth.twoUnfoldings` and `PrefixDepth.oneInsufficient`. I checked the declarations in the export and the upper and lower bounds in a separate Lean import. Substituting one unfolding for two in the upper bound failed with a type mismatch. The lower bound supplies a witness. Both hosts independently generated the same seventh export and replayed it with the same six kernels and axiom set. It reuses the original three Elixir laws. Its result is about recursive dependence in the translated equation. See the [claim and limits](../../advisories/README.md#how-much-recursion-can-affect-the-answer).

All runs use one fixed order, direct first. The paired totals exclude the separate adapter proof. Each time is elapsed milliseconds counted at the host command boundary. There is no adjustment for filesystem caches, contention, memory pressure or VM startup. The study build, extra caller checks, work measurements, direct-only diagnostic and controls also fall outside those totals. The guarded direct result includes `direct_ms + extra_guard_ms`. Direct replay checks the retained digest and runs Lake. Pudding replay additionally regenerates the proof and compares the complete bundle.

The run at `790d68e3ead78553c8b5337b0e99f036de635179` already contained the seven finite regressions. Its guarded direct, review, direct replay and Pudding replay times totaled 38,259, 43,979, 123,320 and 167,099 ms respectively before adding the separate adapter experiment. An earlier clean run at `fbdee14386a11ecbf01a14331e931ee20fa087f3` had the same five pairs, diagnostic and 14 controls, before the six additional finite regressions. Its combined times were 37,571 ms for guarded direct, 44,111 ms for review, 123,254 ms for direct replay and 168,724 ms for Pudding replay. These observations do not estimate human review cost.

During preparation one staging attempt lacked the validator inputs. A later control run reported a thread-creation failure while checker jobs overlapped. Pudding returned `unknown` and the driver stopped. Both attempts are excluded from the timings. I restored the complete input set, used an init process and serialized checker jobs. Fresh runs completed without reducing the control inventory.

## Consumers and prior contracts

The local `mix hex.build` artifact had SHA-256 `504fe762b920459212a4abe876a1f0c575e157db0c75543a0038b5398518f30e`. A second local build reproduced the tarball byte for byte. All 19 packaged files matched the checkout, including both review scripts. Hex metadata listed no package requirements. A production host using the unpacked library without Lynx or Lean ran the policy and received `unsupported` for a proof request. An independent host with explicit Lynx used the same package to review and replay the archive law set. A third, direct host had Lynx 0.4.0, Plug 1.20.6 and Plug's transitive dependencies without Pudding. Its guarded export matched the paired Plug hash.

I ran the original [foundation](../../../foundation/run.sh) and [validator](../../../validator/run.sh) recipes with the updated consumer dependency declarations and controls. Both succeeded offline with the pinned image and six positive kernel checks each. The combined checker rejected the malformed controls. Some individual checkers accepted an empty declaration set. All six rejected the well-formed, tampered validator export. Its successful export matched the pilot archive digest. The original handoffs retain their historical identities.

An initial foundation run failed because its smoke test called the removed starter function. The replacement checks one accepted path and one rejected path through the policy. Both consumers previously had zero-argument admission controls. Lynx warned that these covered one example. The revised false laws quantify over an input. Both must fail specifically in their named law modules for `sorryAx` and leave no export. The four foundation tests and eleven validator tests passed locally and offline. I compared the positive exports before and after changing those controls and found no difference.

I ran the CI-style drivers locally without `--independent`. The newly added foundation step compiled the standalone production host and ran all four checks locally. The five pairs, diagnostic and separate adapter proof had the same export hashes, all 14 controls completed and the skipped checks stayed explicit. Separate local checks covered `mix precommit`, Dialyzer in dev and test, workflow lint and shell lint. The absolute and relative test paths each selected 43 root tests. I ran the generated Absinthe replay command and confirmed the ID, digest and six verdicts. A fresh archive review after the negative control edits produced the same bundle ID and empty policy, build and file diffs.

## Separate upstream experiments

Both patches apply independently to [Lynx 1a12566](https://github.com/josevalim/lynx/tree/1a12566b4b4ba9441326123e22e107829ea54687). Each was tested in its own clone. Both ran the Lean build and Lean tests with `--wfail`, the equivariant target and the Elixir suite with warnings as errors. The [comparator proposal](../../upstream/README.md) passed 217 checks including six laws. The [binary lemmas](../../upstream/binary-lemmas.md) passed 216 including six laws. See the individual drafts for reproduction, maintenance and review requirements.

Ordinary replay accepted both intentionally changed statements. Each challenge then accepted a different proof of its own statement and rejected the new assumption. The proposed public lemmas reduced the five handwritten postludes from 876 lines to 815. The exact eleven statements were checked again. All five changed exports passed six-kernel replay. The selected BEAMs, generated law modules and translated implementations matched the trial with released Lynx. These separate experiments use no new owner decision.

No hosted CI, external posting, package publication, user review trial or deployed build was part of these checks.
