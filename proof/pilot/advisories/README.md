# What the ten recent Hex CVEs can test

The [17 December 2026 sample](2026-12-17.json) includes nine Absinthe disclosures within two minutes and one Oban Web disclosure the previous day. Eight are CWE-407, one is CWE-770 and one is CWE-79. All nine Absinthe disclosures have checks on the fixed release. Two have checked functional laws. The other seven have finite regressions for behavior and selected call counts. The Oban Web report inspired a separate composition exercise. **None of the ten is certified as remediated.** These cases were public and selected during development. A disclosure batch in one project cannot estimate ecosystem prevalence or generalization.

## From advisory to check

In the table, *fixed code* means an unchanged source file from a checksum-pinned public release. *Analogue* means a new example with a related requirement. *Finite* means an executable test for the listed examples. No call count covers arbitrary inputs. Each link goes to the corresponding [Erlang Ecosystem Foundation CNA](https://cna.erlef.org/data-sources) record.

| Public record | Scope | What would count as evidence |
| --- | --- | --- |
| [CVE-2026-141134](https://cna.erlef.org/cves/CVE-2026-141134.html) | Absinthe, repeated directives | **Fixed code, finite only.** [Check duplicate diagnostics and grouping calls](../absinthe/directives.exs) for ordinary, repeatable and unresolved directives, including nested scopes. A general bound remains open. |
| [CVE-2026-150367](https://cna.erlef.org/cves/CVE-2026-150367.html) | Absinthe, fragment expansion | [Fixed code, finite](../absinthe/regressions.exs). Preserve projected field order, aliases and scope. A skipped spread leaves the fragment available. A cache hit requires no new collection. |
| [CVE-2026-129750](https://cna.erlef.org/cves/CVE-2026-129750.html) | Absinthe, nested selections | [Fixed code, finite](../absinthe/regressions.exs). Preserve all field links and locations at six depths. The number of node visits cannot bound the work inside a comparison. |
| [CVE-2026-150520](https://cna.erlef.org/cves/CVE-2026-150520.html) | Absinthe, name conversion | **Fixed code.** Three [laws](../absinthe/predicates.ex) check the prefix split, progress and field adapter result. [Two unfoldings](#how-much-recursion-can-affect-the-answer) suffice. [Call counts](../visits.exs) exercise one family of names. The time bound remains open. |
| [CVE-2026-140444](https://cna.erlef.org/cves/CVE-2026-140444.html) | Absinthe, collecting validation errors | [Fixed code, finite](../absinthe/regressions.exs). Retain errors on the raw variable and the normalized leaf exactly once, without walking the raw subtree again. |
| [CVE-2026-152216](https://cna.erlef.org/cves/CVE-2026-152216.html) | Absinthe, document validation | [Fixed code, finite](../absinthe/regressions.exs). Check operation-name diagnostics and one grouping call per invocation of this phase. Other passes remain open. |
| [CVE-2026-149194](https://cna.erlef.org/cves/CVE-2026-149194.html) | Absinthe, processing variable values | [Fixed code, finite](../absinthe/regressions.exs). Vary value size and uses independently. Check that reuse in the parse phase respects type and definition location. |
| [CVE-2026-151143](https://cna.erlef.org/cves/CVE-2026-151143.html) | Absinthe, integer diagnostics | **Fixed code.** A [direct Lynx law](../diagnostic/run.exs) checks exact placeholder text for the large-integer branch. Boundary examples also exercise the two-argument formatter. Parsing, total work and whole-message limits remain open. |
| [CVE-2026-146746](https://cna.erlef.org/cves/CVE-2026-146746.html) | Absinthe, fragment cycles | [Fixed code, finite](../absinthe/regressions.exs). Compare cycle reports to reachability on all three-vertex graphs. Check dependency order on acyclic graphs. |
| [CVE-2026-146897](https://cna.erlef.org/cves/CVE-2026-146897.html) | Oban Web, highlighted suggestions | **Analogue.** [Plug text substitution and three-segment composition](../plug/predicates.ex) preserve untrusted text around constant markup. No Oban Web or browser guarantee. |

### What Lynx established on published Absinthe code

[Absinthe 1.14.2 on Hex](https://hex.pm/packages/absinthe/1.14.2) supplies the nine cases. The [build script](../absinthe/extract.exs) verifies the tarball SHA-256 before unpacking the source files. It builds the release in the run directory, without a new Pudding dependency or a source edit. The build's `inputs.json` records the exact relevant files. There is no use of a vulnerable release.

* The [name conversion change](https://github.com/absinthe-graphql/absinthe/commit/40d96dd3afa09b380000fc92cb9a152200271d4d) separated prefix handling from conversion. For every binary, [the checked derivation](../absinthe/postlude/PrefixProof.lean) relates the splitter to a recursive byte specification. The parts concatenate to the input. The suffix cannot take another leading-pair branch. For role `:field`, the actual adapter returns that prefix followed by the shipped `Utils.underscore/1` of the suffix. The **returned** byte length is at most twice the original length. The proof establishes normal return even though Lynx uses `partial_fixpoint` for the adapter. This is not a bound on temporary allocation, copying or runtime. Agreement with `Macro.underscore/1` is finite.
* The [integer formatting change](https://github.com/absinthe-graphql/absinthe/commit/d68557af9f971ee68490382f01e267fce0c7a33e) checks magnitude before rendering. For either sign and magnitude at least `10^100`, a default integer node passed to `Absinthe.Blueprint.Input.inspect/1` returns the exact placeholder. [The proof](../diagnostic/postlude/DiagnosticProof.lean) uses the actual consolidated `String.Chars` dispatch and its integer implementation to print the constant limit. The other protocol implementations, `Kernel.inspect/1` and selected collection calls are explicit Lynx cutoffs. Reaching one would exhaust evaluation and fail the law. Pudding does not support those inputs. The [standalone script](../diagnostic/run.exs) requires the exact implementation and report inventories. Both formatter arities get eight concrete examples apiece. Only the one-argument large-integer case is a theorem.

### How much recursion can affect the answer

The [additional proof](../absinthe/depth/PrefixDepth.lean) asks how far we must follow the adapter’s own recursion to determine its result. It uses the public equation for the translated `to_internal_name/2`. Call the right side `step`, with a parameter for what to do at a recursive call. Supplying the adapter itself recovers its equation. Supplying a function that always fails represents stopping at that depth.

* **Two unfoldings suffice.** For every binary input, every role and every choice of the deeper function, `step (step next)` gives exactly the adapter’s result. If the first step recurses, it uses the suffix from the real splitter. The previously proved progress condition rules out the recursive branch on that suffix.
* **One can be insufficient.** For the two bytes `__` and role `:field`, returning an empty binary at the first recursive call and returning exhaustion give different results. The upper bound is tight for this equation.

The [separate direct run](../README.md#check-the-adapter-equation) verifies the original three laws again. It checks that both translated implementation modules, the predicate module and the original proof are identical, and that the only changes to the generated laws are imports of the additional proof. The new declarations concern the equation, so they do not increase the count of Elixir laws.

This proof bounds which recursive results can matter. It cannot count discarded work, measure copying or bound the work of the splitter and converter. In the [finite observations](../visits.exs), a name starting with 256 underscores required two adapter calls and 129 calls to the trimming helper. The helper’s work still grows with the input.

### Seven finite regressions on the same release

The [repeated-directive fix](https://github.com/absinthe-graphql/absinthe/security/advisories/GHSA-w8f8-qh97-4q77) groups known directives per field. The [regression](../absinthe/directives.exs) runs the shipped validation phase on all 341 lists of length zero through four drawn from two nonrepeatable, one repeatable and one unresolved directive, plus a nested example. A separate oracle checks directive order, flags, error text and source locations. Each result is checked first on ordinary BEAMs and then under call counting. The phase made 343 calls to `Enum.frequencies_by/2` across 343 nonempty fields and 630 calls to `check_duplicates/2` for 630 nonrepeatable occurrences. This is a regression on the chosen nodes. It does not establish a bound on the operations inside either function or on document validation.

[The other six checks](../absinthe/regressions.exs) cover 661 cases. Each runs on ordinary BEAMs first and then with OTP call counting in a fresh VM dedicated to this script. The script checks the module paths, executable identities and file hashes recorded by the build. The test checks results and the cumulative count after **each** case. These are small in-memory phase inputs. No parser, network, server, request generator or wall-clock threshold participates.

| Area and change | Independent expectation | Measured operation in the fixed release |
| --- | --- | --- |
| [Fragment collection](https://github.com/absinthe-graphql/absinthe/commit/40d96dd3afa09b380000fc92cb9a152200271d4d) | Four cases. The first path returns an ordinary field and an aliased field. A cache hit preserves both. A second path collects the same fragment anew. | 12 calls to `conditionally_collect/8`. Three per case regardless of one to four active spreads of the first fragment. |
| [Schema traversal](https://github.com/absinthe-graphql/absinthe/security/advisories/GHSA-42hg-ch3c-689m) | At each depth from one through six a minimal schema resolves every nested field, preserving the original locations. | 33 calls to `set_children/3`, one per blueprint, operation or field. This would miss a more expensive comparison within one visit. |
| [Error collection](https://github.com/absinthe-graphql/absinthe/security/advisories/GHSA-3574-xh5j-gmv3) | Six inputs at zero to five levels of lists. Collect the variable and normalized errors once each, in order. | 66 calls to `handle_node/2`. Six visits plus two per list level. |
| [Operation names](https://github.com/absinthe-graphql/absinthe/commit/c139a6ff77271aad665492c98841989729f25d07) | All 121 lists of length zero to four over two names and an anonymous operation. Count duplicates separately and check flags, messages and locations. | 121 calls to `Enum.frequencies_by/2`. This exercises only `UniqueOperationNames` within the larger advisory. |
| [Variable coercion](https://github.com/absinthe-graphql/absinthe/commit/6bcf71bfcaff7d9e48a432a296771b2d82aa3bfd) | Twelve combinations of list length and use count. Two operations supply different values for the same variable name. Two scalar parsers produce different results. All uses must receive the right list. | 48 calls to `coerce_tagged/3`. Four per case, one for each type and definition location. |
| [Fragment cycles](https://github.com/absinthe-graphql/absinthe/security/advisories/GHSA-jrh3-jm8g-w698) | All 512 directed graphs on three labelled vertices, including self-loops. Paths of length one to three identify cyclic components independently. Verify the first reported vertex per component, the reported edges and the ordering on acyclic inputs. | 1,536 calls to `connect/3`, one per vertex. Edge processing and message sizes remain separate costs. |

### Why a short answer can still be expensive

The [synthetic preview](../budget/predicates.ex) compares two ways to limit a diagnostic to 32 bytes. Both return exactly the requested preview on every binary in the model. The [other law](../budget/postlude/BudgetProof.lean) establishes that the explicit visit counter equals the input length. In a separate VM a third, deliberately repetitive control returns the same answer while revisiting every nonempty suffix. For 256 bytes the direct, eager and repeated versions call `visits/1` **0, 257 and 33,152 times** respectively, including the base cases. Zero calls to that function does not mean zero work. No instrumented execution is used as proof evidence.

An actionable cost contract needs an explicit unit and a link to the implementation. For example, count expansions, copied bytes and output bytes separately, test the counters against ordinary execution, then prove a bound on the counter in terms of independent input dimensions. Even that would leave the cost of an individual operation and the correspondence to BEAM execution to be justified.

### Why the renderer matters

The [Oban Web fix](https://github.com/oban-bg/oban_web/commit/4f6fed6ba5641c0c767a1e546fe54a4bfc33c76c) keeps template markup distinct from text. The synthetic composition uses two fixed `mark` tags and three arbitrary binaries. The Plug laws pin substitution of five bytes, preservation of every other byte, and equality after flattening iodata. A different template, matching step, output context, parser or renderer needs its own claim. A correct primitive can still be called on the wrong fragment.

## Selection and attribution

The [selector](sample.exs) reads the [OSV bulk data for Hex](https://storage.googleapis.com/osv-vulnerabilities/Hex/all.zip) locally. It discards withdrawn records, requires an affected Hex package, expands CVE IDs and aliases, keeps the earliest publication per CVE, and orders by publication descending with record ID and CVE as tie breakers. Modification times never advance an old disclosure. At retrieval on 17 December 2026, 548 raw records yielded 546 nonwithdrawn Hex records and 467 eligible distinct CVEs. The first ten nonwithdrawn records by publication also matched the selected ten CVEs exactly. All ten chosen rows were checked against their corresponding EEF OSV records for identifier, package, publication time and weakness.

Reproduce the selection from the repository root while the [object generation](https://storage.googleapis.com/osv-vulnerabilities/Hex/all.zip?generation=1797477519324265) remains available.

```sh
mkdir -p tmp
curl -fSL 'https://storage.googleapis.com/osv-vulnerabilities/Hex/all.zip?generation=1797477519324265' -o tmp/hex.zip
elixir proof/pilot/advisories/select.exs tmp/hex.zip >tmp/sample.json
cmp tmp/sample.json proof/pilot/advisories/2026-12-17.json
```

For a new review, use the moving bulk URL and a new dated file. Check the new records and their public fixes manually. No feed update automatically modifies a policy, runs code or confers approval.

Selected metadata is adapted from EEF CNA OSV records via [OSV](https://google.github.io/osv.dev/data/), with attribution to the **Erlang Ecosystem Foundation CNA** under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) per its [data licence](https://cna.erlef.org/data-licensing). Only the listed fields were retained and reordered. Test ideas, interpretations and coverage assessments are Pudding's own.
