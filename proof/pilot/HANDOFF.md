# Decision after the Lynx 0.4 pilot

**Lead with direct Lynx security proofs. Keep Pudding as an optional review tool for repeated changes. Pause the broader platform.** The best next investment is reusable proof work in Lynx, especially for byte scanners, and small contracts backed by real release examples. Pudding can make a review easier to inspect, but these runs do not establish a saving in maintainer time.

This is a development study of [Pudding at 6086bca](https://github.com/houllette/pudding/tree/6086bca68e6db2d6e46dfc3739e4b121a72c33f7) and the changes in this branch, using [Lynx 0.4.0](https://hexdocs.pm/lynx/0.4.0/Lynx.html#verify/3). The [run guide](README.md) covers reproduction, trust and the artifact layout. The [advisory mapping](advisories/README.md) gives sources, selection, attribution and a disposition for every record.

## What changed the decision

* A guarded direct script did most of the work. It detected stale inputs and exports and could detect valid proofs of the wrong statements with a protected hash of the generated laws. Use this option first for a small, stable set of laws.
* Pudding caught a different error in **two newly pinned plans**. The maintainer had named an existing function that the postcondition did not reference. The exported proof stayed byte-identical in both cases and both direct scripts still passed. Pudding also separated a wording change with an identical export from an implementation change with an identical policy. This justifies keeping an opt-in reviewer. A direct workflow could add the same checks.
* Proof maintenance dominated the meaningful change we tried. A harmless archive refactor preserved the public result but changed the translation enough to break the proof. Neither route could recover without editing the Lean proof. The review layer does not make that work disappear.
* The ten most recent public Hex CVEs in the pinned sample include nine resource-related disclosures in a single Absinthe batch. Output correctness alone cannot answer their main question. A fixed-release property, a measured work regression and a proof of an asymptotic cost bound are three different results.
* The most useful resource result came from the adapter’s own recursion. For any binary, [two unfoldings suffice to determine the result](advisories/README.md#how-much-recursion-can-affect-the-answer). A single unfolding can leave the answer dependent on a recursive call. On the longest measured prefix, the adapter ran twice and the trimming helper ran 129 times. Bounding the adapter alone leaves real work unaccounted for.

## What ran

| Case | Direct laws | Ordinary BEAM observations | Boundary |
| --- | ---: | --- | --- |
| [Archive](archive/plan.json) | 2 | 12 binaries, 6 nonbinaries and the synthetic violation | Exact component policy and nonbinary wrapper. No filesystem or ZIP claim. |
| [Plug 1.20.6](plug/plan.json) | 3 | 65,796 byte inputs and 729 fragment triples | Exact text substitution, flattened iodata and a synthetic highlight function. No claim about Oban Web. |
| [Bandit 1.16.0](bandit/plan.json) | 1 | 65,536 byte pairs, 512 single/interior cases, 4 examples and 12 separate caller checks | The value classifier permits HTAB. The HTTP/2 caller also rejects leading or trailing whitespace. |
| [Preview](budget/plan.json) | 2 | 75 sizes, plus ten separate work observations | Same bounded output and an explicit visit count. No cost theorem about BEAM. |
| [Absinthe 1.14.2](absinthe/plan.json) | 3 | 8,704 prefix/tail pairs and 2,923 name comparisons | Exact split, progress, field adapter normal return and returned bytes at most twice input length. Agreement with `Macro.underscore/1` is finite. |
| [Absinthe diagnostic](diagnostic/run.exs) | 1 | Eight boundary cases per formatter arity | Direct only. Exact large-integer placeholder for `inspect/1` on default integer nodes. Consolidated protocol dispatch and 15 explicit cutoffs are unsupported by the review plan. |

The first five rows use the same review logic across three external packages and two development examples. The last row is deliberately outside the paired comparison. The [directive regression](absinthe/directives.exs) and [six other checks](absinthe/regressions.exs) exercise the other seven Absinthe disclosures on the fixed release. They compare behavior and selected call counts on finite inputs. They have no theorem. All examples and the sample itself are excluded from future held-out evaluation.

Bandit is an older comparison outside the ten. Its [published mitigation](https://github.com/mtrudel/bandit/security/advisories/GHSA-x3gh-xhj4-3vq8) and [HTTP/2 field rules](https://www.rfc-editor.org/rfc/rfc9113.html#section-8.2.1) motivated checking the [caller](bandit/caller.exs) as well as the primitive. These in-memory checks use no socket or remote service. They do not certify protocol compliance.

### Additional check on the adapter

The [supplementary Lean proof](absinthe/depth/PrefixDepth.lean) uses the public `eq_def` theorem for the compiled Absinthe adapter. It replaces references to the adapter on the right side of that equation with a parameter and proves that supplying the adapter itself recovers the original equation. The two-step proof then quantifies over **every** deeper continuation, including one that always fails. A separate existence proof shows that one step is insufficient even for the field role.

This [direct-only experiment](README.md#check-the-adapter-equation) keeps the documented `partial_fixpoint` annotation. In a preliminary attempt, the termination tactic received the extraction and split equations without the specific pattern facts needed for a zero-or-one decreasing measure. That attempt established nothing. The successful argument is about dependence on recursive answers. It establishes no operational call count, allocation limit or runtime bound. The three original Elixir laws remain the same, so this extra export is reported separately from the paired runs.

## How the comparison worked

Both routes use the [same direct runner](../../priv/review/direct.exs), compiled target artifacts, predicates, checks, postludes and `Lynx.verify/3` options. Proof generation uses kernel trust, fresh debug output and export, no proof cache, two Lean threads, recursion depth 4,096 and 2,000,000 heartbeats. The launcher budgets 600 seconds for direct execution and 600 seconds per checker invocation. Pudding separately elaborates the expected types under the same process timeout. Timings include VM startup, run sequentially with direct first and exclude initial builds, downloads and human work.

The [direct baseline](baseline.exs) checks a protected plan and definition hashes. The [additional guard](guard.exs) checks the compiled Lynx source location and generated law file. Direct replay hashes the current inputs and retained export before calling Lake. Pudding takes a larger snapshot, checks the exact types and named target occurrences and compares the complete regenerated contents before calling Lake. This extra work is included in its replay time.

A proof is a statement about the translated model under canonical input premises, successful evaluation and the stated domain. The postconditions demand a normal successful return, including in cases that use `partial_fixpoint`. The pilot trusts local inputs and tooling, sufficient resources, compilation, debug information, translation and runtime models. No build-to-deployment attestation or model-conformance result follows. The six Lake checks concern the exported Lean declarations. They cannot establish which policy an owner meant to request.

## Measured overhead

The [qualification record](evidence/2026-12-17/README.md) includes input hashes, timings, export hashes and checker logs. Both hosts reproduced the same six positive exports. Each passed all six kernels with only `Classical.choice`, `Quot.sound` and `propext`. The extra adapter export passed the same checks. All three clean Linux builds reproduced the same five review IDs.

Times below are wall-clock seconds summed over the five paired cases. Each row is one run. The macOS host launches a Linux container for each independent check. The last two Linux runs include additional advisory regressions. These and the supplementary proof are excluded from these timings.

| Host | Guarded direct | Pudding review | Direct replay | Pudding replay |
| --- | ---: | ---: | ---: | ---: |
| Linux ARM64, first run | 37.57 | 44.11 | 123.25 | 168.72 |
| Linux ARM64, second run | 38.26 | 43.98 | 123.32 | 167.10 |
| Linux ARM64, final run | 36.88 | 43.98 | 123.60 | 167.64 |
| macOS ARM64 | 38.93 | 45.85 | 152.33 | 199.50 |

Pudding cost extra machine time on each run. On the final Linux build, generation and independent replay together took 160.487 seconds with guarded direct scripts and 211.624 seconds with Pudding. The extra 51.137 seconds across five cases include the cost of regenerating and comparing proofs on replay. The clearest benefit was making the intended target and scope changes visible. We have no human review timings, so there is no evidence of net time savings.

A separate Plug host reproduced its export using only Lynx, Plug and their normal dependencies. The unpacked Pudding package ran the production policy with no Lynx or Lean. A second consumer explicitly included Lynx and reproduced the archive export.

For existing consumers, the placeholder `Pudding.hello/0` is gone. The [production policy check](../../test/fixtures/projects/policy_only/check.exs) exercises the public policy. Proof hosts that previously received Lynx transitively must [declare it](../../README.md#use-in-another-mix-project) and keep the lock and toolchain pinned.

## Controls and mistakes

[The control driver](controls.exs) asserts the reason for each expected failure. No negative case is counted as a positive security law.

| Change | Direct result | Pudding result |
| --- | --- | --- |
| Omit a law or narrow the guard under the old plan pin | Both refused | Both refused |
| Request the nonbinary wrapper twice under the right names | Raw Lynx and six kernels accept. Definition and law hashes change. | Exact statement check refuses the missing binary obligation. |
| Assume the very result the second law should establish | Raw Lynx and six kernels accept. Predicate hashes match. Extra law guard refuses. | Exact statement check refuses. |
| Give a newly pinned law the wrong existing target in the synthetic preview or Plug | Both missed, including with the extra guard | Both refused because the named function was absent from the translated postcondition. |
| Add an exclusion in a newly pinned Plug plan | Same export, new baseline ID | Accepts a fresh result and shows only the exclusion and plan file change. |
| Substitute a different valid export | Refused by retained ID | Refused under old ID, then refused on reproduction under a new self-issued ID. |
| Mix a same-version Lynx build and a different checkout | Baseline missed. Extra source check refused. | Refused before proof generation. |
| Change selected target or dependency BEAM | Stale replay refused in both cases | Stale replay refused in both cases |
| Move the archive forbidden set into a module attribute | Old proof fails. Fresh proof passes after editing. | Same. Policy diff empty, changed BEAM, proof, translations and export visible. |
| Strengthen the actual predicate with unchanged names and passing examples | Refused on protected definitions | Refused on protected definitions |
| Return the wrong result in the synthetic validator | Failed ordinary check | Failed ordinary check |

The [two wrong requests](negative.exs) were made deliberately through the public Lynx API, outside the protected driver. They are valid proofs of weaker statements. They demonstrate what name matching misses, without implying a bypass of an immutable plan or a Lynx defect. Checking whether a named function occurs in a term is also limited. A dead branch could mention the right function. Both approaches still need a competent review of the specification, its guards and its implementation.

The [witness](witness.exs) separately loads the retained uninstrumented BEAMs and checks executable identity. It reproduces the synthetic violation on `".."` and the required rejection by both the reference and the fixed validator. A failed proof by itself never supplies that evidence.

Both approaches initially blocked the benign refactor. The new translation uses `Term.isMember` where the old one used `Erlang.lists.member`. The [candidate postlude patch](archive/refactor.patch) adds nine lines and removes ten, leaving the frozen policy, reference and historical proof unchanged. One failed first attempt on one tested refactor gives no general false-positive rate. We did not time human reviewers. **Reviewer minutes and review-time savings are unknown.**

## Scope after this run

Keep [Phases 01–03](../../implementation/README.md) as historical evidence. The [Phase 04 draft at eb7ef94](https://github.com/houllette/pudding/pull/6) stays shelved. Its BEAM preflight and content-addressed manifest informed this narrower trusted-build pilot. No gate in 04–13 has passed. The original archive policy keeps its owner decision. Every pilot binding is a candidate. Every product observation remains `unknown`.

[Lynx PR #94](https://github.com/josevalim/lynx/pull/94) proposes two public lemmas for binary guards and tail patterns. In a separate checkout, the [tested patch](upstream/binary-lemmas.md) eliminated 61 lines across five postludes while leaving the generated implementations and law sources unchanged. The pilot still uses Lynx 0.4.0. Adopting a release with the lemmas requires a new pin and fresh verification.

[Lynx issue #95](https://github.com/josevalim/lynx/issues/95) asks where to supply the extra declarations that Lake needs to compare a proof with an independently trusted statement. The [reproducer and experimental patch](upstream/README.md) accompany the design discussion. With the patch, Lake accepted different proofs of the same Absinthe obligations and rejected a circular version of `converted/1` that all six kernels accepted on its own. A comparator still cannot check human labels or exclusions absent from the export. On stock 0.4.0 ordinary replay works and independent challenge comparison remains blocked.

Before resuming broader engineering, observe maintainers reviewing unfamiliar changes with both workflows. Measure missed changes, false alarms, proof edits and active review minutes. If context reporting repeatedly earns its cost, address isolated capture, model conformance and protected receipt validation in that order. Until then, keep autonomous discovery, repair, worker infrastructure and cross-build reuse paused. For resource advisories, prioritize a work unit linked to the implementation and a proof of its bound separately from its output.
