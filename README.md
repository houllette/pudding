# Pudding

Pudding is a set of security contracts, executable examples and a **maintainer review pilot** for [Lynx](https://hex.pm/packages/lynx/0.4.0). Start with a concrete property and a direct Lynx proof. Use the Mix tasks here to inspect which claims were checked, compare two builds and reproduce an export.

In this checkout start at `proof/pilot/README.md`. The [pilot decision and measurements](https://github.com/houllette/pudding/blob/main/proof/pilot/HANDOFF.md) explain why the broader [implementation plan](https://github.com/houllette/pudding/blob/main/implementation/README.md) is paused. The [ten-advisory study](https://github.com/houllette/pudding/blob/main/proof/pilot/advisories/README.md) connects the examples to published Elixir fixes and identifies what these methods leave open.

## What you can check

| Example | Claim and limit |
| --- | --- |
| [Archive-path validator](https://github.com/houllette/pudding/blob/main/test/fixtures/contracts/README.md) | Exact byte policy on binaries and a separate error result on nonbinaries. Filesystem interpretation and extraction are outside the contract. |
| [Plug.HTML](https://github.com/houllette/pudding/blob/main/proof/pilot/plug/predicates.ex) | Exact substitution for five bytes in the string and iodata APIs, plus synthetic composition around fixed markup. Rendering context still matters. |
| [Bandit](https://github.com/houllette/pudding/blob/main/proof/pilot/bandit/predicates.ex) | Exact field-value byte classifier, with separate finite checks at the HTTP/2 caller. |
| [Absinthe](https://github.com/houllette/pudding/blob/main/proof/pilot/absinthe/predicates.ex) | Prefix handling, normal return and a bound on the size of a converted field name in a fixed Hex release. A separate [direct example](https://github.com/houllette/pudding/blob/main/proof/pilot/diagnostic/run.exs) checks the large-integer diagnostic. [Seven finite regressions](https://github.com/houllette/pudding/blob/main/proof/pilot/advisories/README.md#seven-finite-regressions-on-the-same-release) cover validation, projection and variable handling. |
| [Work and output](https://github.com/houllette/pudding/blob/main/proof/pilot/budget/predicates.ex) | Two synthetic previews with the same bounded output. Function-call counts show how different the work can be. |

A checked law describes the translated model under the recorded assumptions. Compiler correspondence, model conformance, deployment identity, time and memory costs remain separate questions. Only the original archive policy has a recorded acceptance. All pilot bindings are candidates. **No command here issues a product `proved` receipt.**

## Try a local review

Use a trusted checkout. These commands execute the build, Elixir checks and Lean proof code. Review the plan, its input hashes, the proof sources and the pin before trusting them. Keep the pin outside any proposed change.

Install the versions in [`.tool-versions`](https://github.com/houllette/pudding/blob/main/.tool-versions) with `mise install` or `asdf install`. Put the toolchain from [`lean-toolchain`](https://github.com/houllette/pudding/blob/main/lean-toolchain) on `PATH` before compiling Lynx. Use an environment with GNU `timeout` and `sha256sum`.

```sh
mix deps.get --check-locked
mix compile --warnings-as-errors
mkdir -p tmp
pin=ca0764f421f19a371b705a9d70a9fdb45106b429611615e837b1236b72bbca38
mix pudding.review --plan proof/pilot/plug/plan.json --pin "$pin" --out tmp/plug-review
```

Use a new output directory for every run. The report lists the exact obligations, target functions, assumptions, exclusions, finite BEAM samples, bundle ID, export hash and replay command. Save the ID independently. Add `--json` for machine-readable output or both `--against OLD_DIRECTORY --previous-id OLD_ID` to see changes.

Run the printed `mix pudding.replay` command in the same compiled environment. Independent checking requires Linux with working bubblewrap or a trusted local Linux image specified by ID. The [pilot guide](https://github.com/houllette/pudding/blob/main/proof/pilot/README.md) covers both, the standalone direct CI scripts and the full comparison. Successful replay leaves the [product observation](docs/verification/results.md) at `unknown`.

## Use in another Mix project

Pudding is an experimental library. A local proof host can opt into both dependencies in dev. Replace the example path with the trusted checkout.

```elixir
[
  {:pudding, path: "../pudding", only: :dev, runtime: false},
  {:lynx, "~> 0.4.0", only: :dev, runtime: false}
]
```

Keep the host lock and toolchain pinned. A [production policy-only consumer](https://github.com/houllette/pudding/blob/main/test/fixtures/projects/policy_only/mix.exs) can use `Pudding.Contracts.PathPolicy.expected/1` without installing Lynx. Existing proof hosts that used Lynx transitively need the explicit dependency.

## Development

```sh
mix test --warnings-as-errors
mix precommit
mix dialyzer
```

`mix precommit` covers audits, compilation, formatting, lint, usage rules, compile-time dependencies, docs, unit tests and production consumers. CI also exercises the proof examples, controls, workflow lint and Dialyzer. PR checks use editable code and pins. Run independent qualification separately. The [original validator evidence](https://github.com/houllette/pudding/blob/main/proof/validator/README.md) retains its own recipe and scope.

[Agent instructions](https://github.com/houllette/pudding/blob/main/AGENTS.md) include generated usage rules. Run `mix usage_rules.sync --yes` after dependency changes. `mix tidewave` serves local development tooling on loopback at `http://localhost:4000/tidewave/mcp`.

## License

[MIT](https://github.com/houllette/pudding/blob/main/LICENSE) for Pudding. The [advisory metadata](https://github.com/houllette/pudding/blob/main/proof/pilot/advisories/README.md#selection-and-attribution) has separate attribution and licensing.
