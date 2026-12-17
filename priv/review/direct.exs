# Trusted, standalone Lynx runner shared with the direct CI comparison.
# Inputs are staged by the caller. No dependency on Pudding.
import Lynx.Lean

Mix.start()
{:ok, _} = Application.ensure_all_started(:lynx)

plan = File.read!("plan.json") |> JSON.decode!()
true = to_string(Application.spec(:lynx, :vsn)) == plan["toolchain"]["lynx"]

if File.regular?("predicates.ex") do
  [{compiled, bytes}] =
    Code.compile_string(File.read!("predicates.ex"), "/pudding/inputs/predicates.ex")

  true = Atom.to_string(compiled) == plan["module"]
  File.write!("predicates.beam", bytes, [:exclusive])
end

# Module names come from the BEAM atom table. Reject a code-path or loaded-code
# substitution before any check. OTP modules can already be loaded.
check_beams = fn ->
  for name <- plan["beams"] ++ plan["controls"] do
    bytes = File.read!("beam/" <> name <> ".beam")
    {:ok, {module, md5}} = :beam_lib.md5(bytes)
    true = Atom.to_string(module) == name
    {:module, ^module} = Code.ensure_loaded(module)
    true = File.read!(:code.which(module)) == bytes
    ^md5 = :erlang.get_module_info(module, :md5)
  end
end

check_beams.()

{samples, _} =
  try do
    Code.eval_file("checks.exs")
  rescue
    error in MatchError ->
      reraise "BEAM assertion failed in checks.exs. #{Exception.message(error)}", __STACKTRACE__
  end

true = is_map(samples) and map_size(samples) > 0
true = Enum.all?(samples, fn {name, n} -> is_binary(name) and is_integer(n) and n > 0 end)
check_beams.()

source =
  if File.regular?("predicates.ex"),
    do: "predicates.beam",
    else: "beam/" <> plan["module"] <> ".beam"

beam = File.read!(source)
{:ok, {module, []}} = :beam_lib.chunks(beam, [])
true = Atom.to_string(module) == plan["module"]

# Resolve only actual exported functions, never create atoms from plan text.
artifacts = for name <- plan["beams"], do: File.read!("beam/" <> name <> ".beam")

exports =
  for bytes <- [beam | artifacts], reduce: %{} do
    found ->
      {:ok, {mod, [exports: functions]}} = :beam_lib.chunks(bytes, [:exports])

      Enum.reduce(functions, found, fn {fun, arity}, acc ->
        key = Atom.to_string(mod) <> "." <> Atom.to_string(fun) <> "/" <> to_string(arity)
        Map.put(acc, key, {mod, fun, arity})
      end)
  end

for claim <- plan["claims"], do: Map.fetch!(exports, claim["target"])

# No user-provided Lean snippets here. Divergence maps to exhaustion, which
# cannot satisfy the expected successful return of a law.
suffixes =
  Map.new(Map.get(plan, "partial_fixpoints", []), fn name ->
    {Map.fetch!(exports, name), ~LEAN"partial_fixpoint"}
  end)

laws =
  for %{"name" => name, "arguments" => args} = claim <- plan["claims"] do
    variables = Enum.map(args, &Lynx.var(String.to_existing_atom(&1)))

    %{
      name: {String.to_existing_atom(name), variables},
      requires: String.to_existing_atom(claim["requires"]),
      ensures: String.to_existing_atom(claim["ensures"]),
      proof: "exact #{plan["postlude"]}.#{name} #{Enum.join(args, " ")} requires",
      trust: :kernel
    }
  end

reports =
  Lynx.verify(beam, laws,
    cache: false,
    termination_suffixes: suffixes,
    debug: :olean,
    debug_dir: Path.expand("generated"),
    postlude: [Path.expand("postlude")],
    export: Path.expand("proof.ndjson"),
    options: [maxRecDepth: 4096, maxHeartbeats: 2_000_000]
  )

for report <- reports, diagnostic <- report.diagnostics do
  IO.warn("#{report.module} #{diagnostic.message}")
end

true =
  reports != [] and
    Enum.all?(reports, &(&1.status == :ok and not &1.cached and &1.diagnostics == []))

expected =
  Enum.map(plan["claims"], fn c -> c["name"] <> "/" <> to_string(length(c["arguments"])) end)

^expected = for report <- reports, theorem <- report.theorems, do: theorem.name
true = File.stat!("proof.ndjson").size > 0
check_beams.()

modules =
  for r <- reports do
    %{
      module: r.module,
      status: r.status,
      cached: r.cached,
      diagnostics: length(r.diagnostics),
      theorems: Enum.map(r.theorems, & &1.name)
    }
  end

File.write!("direct.json", JSON.encode!(%{modules: modules, samples: samples}), [:exclusive])
IO.puts("Direct Lynx laws checked #{Enum.join(expected, ", ")}")
