# Direct Lynx only. Run in the fresh VM prepared by proof/pilot/run.exs.
# Model the real integer protocol implementation. Every cutoff must be
# unreachable on this domain for the successful-return theorem to hold.
import Lynx.Lean
alias Absinthe.Blueprint.Input
alias Pilot.Diagnostic

[out, ebin] = System.argv()
File.mkdir!(out)
Mix.start()
{:ok, _} = Application.ensure_all_started(:lynx)
~c"0.4.0" = Application.spec(:lynx, :vsn)
{:consolidated, implementations} = String.Chars.__protocol__(:impls)

expected = [
  Atom,
  BitString,
  Date,
  DateTime,
  Float,
  Integer,
  List,
  NaiveDateTime,
  Time,
  URI,
  Version,
  Version.Requirement
]

true = Enum.sort(implementations) == Enum.sort(expected)

for mod <- [Input, Input.Integer] do
  {:module, ^mod} = Code.ensure_loaded(mod)
  path = Path.join(ebin, Atom.to_string(mod) <> ".beam")
  true = List.to_string(:code.which(mod)) == path
  {:ok, {^mod, hash}} = :beam_lib.md5(File.read!(path))
  ^hash = :erlang.get_module_info(mod, :md5)
end

[{Diagnostic, beam}] =
  Code.compile_string(
    File.read!(Path.join(__DIR__, "predicates.ex")),
    "/pudding/inputs/predicates.ex"
  )

cutoff = 10 ** 100

for sign <- [-1, 1], n <- [cutoff - 1, cutoff, cutoff + 1, 10 ** 104] do
  value = sign * n
  large = n >= cutoff
  ^large = Diagnostic.large(value)
  ^large = Diagnostic.abbreviated(value)
  node = %Input.Integer{value: value}
  rendered = if large, do: "<integer of more than 100 digits>", else: Integer.to_string(value)
  ^rendered = Input.inspect(node)
  ^rendered = Input.inspect(node, 150)
end

unreachable =
  for impl <- expected, impl != Integer, do: {Module.concat(String.Chars, impl), :to_string, 1}

cutoffs = [
  {Enum, :map, 2},
  {Enum, :filter, 2},
  {Enum, :join, 2},
  {Kernel, :inspect, 1} | unreachable
]

law = %{
  name: {:abbreviated, [Lynx.var(:input)]},
  requires: :large,
  ensures: :abbreviated,
  trust: :kernel,
  proof: "exact DiagnosticProof.abbreviated input requires"
}

export = Path.join(out, "proof.ndjson")

reports =
  Lynx.verify(beam, [law],
    cache: false,
    debug: :olean,
    debug_dir: Path.join(out, "generated"),
    postlude: [Path.join(__DIR__, "postlude")],
    export: export,
    cutoffs: cutoffs,
    termination_suffixes: %{{Input, :inspect, 1} => ~LEAN"partial_fixpoint"},
    options: [maxRecDepth: 4096, maxHeartbeats: 2_000_000]
  )

for r <- reports, d <- r.diagnostics, do: IO.warn("#{r.module} #{d.message}")
true = Enum.all?(reports, &(&1.status == :ok and not &1.cached and &1.diagnostics == []))

["abbreviated/1"] =
  for r <- reports, t <- r.theorems, r.module == "Elixir.Pilot.Diagnostic._laws", do: t.name

1 = Enum.sum(Enum.map(reports, &length(&1.theorems)))

modules = ~w(Elixir.Pilot.Diagnostic Elixir.Pilot.Diagnostic._laws Erlang.program DiagnosticProof
  Elixir.Absinthe.Blueprint.Input Elixir.String.Chars Elixir.String.Chars.Integer)
stubs = cutoffs |> Enum.map(&(Atom.to_string(elem(&1, 0)) <> "._cutoffs")) |> Enum.uniq()
true = Enum.sort(modules ++ stubs) == Enum.sort(Enum.map(reports, & &1.module))

hash = fn path -> :crypto.hash(:sha256, File.read!(path)) |> Base.encode16(case: :lower) end
generated = Path.join([out, "generated", "Elixir/Pilot/Diagnostic"])

checks = %{
  "predicates" => hash.(generated <> ".lean"),
  "law" => hash.(Path.join(generated, "_laws.lean"))
}

^checks = File.read!(Path.join(__DIR__, "pins.json")) |> JSON.decode!()
true = File.stat!(export).size > 0
cutoff_names = for {m, f, a} <- cutoffs, do: "#{Atom.to_string(m)}.#{f}/#{a}"

result = %{
  law: "Elixir.Pilot.Diagnostic._laws.«abbreviated/1»",
  target: "Elixir.Absinthe.Blueprint.Input.inspect/1",
  policy: "candidate",
  product_outcome: "unknown",
  pudding_support: "unsupported",
  pudding_limit: "consolidated protocol and explicit cutoffs",
  partial_fixpoint: "Elixir.Absinthe.Blueprint.Input.inspect/1",
  cutoffs: cutoff_names,
  pins: checks,
  export_sha256: hash.(export),
  beam_examples_per_arity: 8
}

File.write!(Path.join(out, "summary.json"), :json.format(result), [:exclusive])
IO.puts("Direct Lynx large-integer law checked. No Pudding review.")
