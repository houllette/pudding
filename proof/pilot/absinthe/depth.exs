# A separate direct study after the five paired cases. No Pudding calls.
# Run with the pinned Lynx ebin on the code path in a fresh trusted VM.
import Lynx.Lean

[trial, output] = System.argv()
out = Path.expand(output)
File.mkdir!(out)
Mix.start()
{:ok, _} = Application.ensure_all_started(:lynx)
~c"0.4.0" = Application.spec(:lynx, :vsn)
base = Path.expand("absinthe/direct", trial)
study = Path.expand("study", trial)
hash = fn bytes -> :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower) end
inputs = File.read!(Path.join(study, "inputs.json")) |> JSON.decode!()
"1b1dd72aa0643c3387cbe4751eb98fa1a981ee5e0febdca545bbf509523b01d9" = inputs["tar_sha256"]

beam_dir = Path.join(base, "beam")
true = Code.prepend_path(beam_dir)

for module <- [Absinthe.Utils, Absinthe.Adapter.LanguageConventions] do
  file = Atom.to_string(module) <> ".beam"
  bytes = File.read!(Path.join(beam_dir, file))
  true = hash.(bytes) == inputs["files"]["ebin/" <> file]
  true = bytes == File.read!(Path.join([study, "ebin", file]))
  {:module, ^module} = Code.ensure_loaded(module)
  true = bytes == File.read!(:code.which(module))
  {:ok, {^module, md5}} = :beam_lib.md5(bytes)
  ^md5 = :erlang.get_module_info(module, :md5)
end

[{Pilot.Prefix, beam}] =
  Code.compile_string(
    File.read!(Path.join(__DIR__, "predicates.ex")),
    "/pudding/inputs/predicates.ex"
  )

^beam = File.read!(Path.join(base, "predicates.beam"))

laws =
  for name <- [:exact, :progress, :converted] do
    %{
      name: {name, [Lynx.var(:input)]},
      requires: :binary,
      ensures: name,
      trust: :kernel,
      proof: "exact PrefixProof.#{name} input requires"
    }
  end

export = Path.join(out, "proof.ndjson")
generated = Path.join(out, "generated")

reports =
  Lynx.verify(beam, laws,
    cache: false,
    debug: :olean,
    debug_dir: generated,
    postlude: [Path.join(__DIR__, "postlude"), Path.join(__DIR__, "depth")],
    export: export,
    termination_suffixes: %{
      {Absinthe.Adapter.LanguageConventions, :to_internal_name, 2} => ~LEAN"partial_fixpoint"
    },
    options: [maxRecDepth: 4096, maxHeartbeats: 2_000_000]
  )

for r <- reports, d <- r.diagnostics, do: IO.warn("#{r.module} #{d.message}")
true = Enum.all?(reports, &(&1.status == :ok and not &1.cached and &1.diagnostics == []))

["exact/1", "progress/1", "converted/1"] =
  for r <- reports, r.module == "Elixir.Pilot.Prefix._laws", t <- r.theorems, do: t.name

unchanged =
  ~w(Elixir.Absinthe.Utils Elixir.Absinthe.Adapter.LanguageConventions Elixir.Pilot.Prefix PrefixProof)

expected = Enum.sort(["Elixir.Pilot.Prefix._laws", "PrefixDepth" | unchanged])
^expected = Enum.sort(Enum.map(reports, & &1.module))

for module <- unchanged do
  file = String.replace(module, ".", "/") <> ".lean"

  true =
    File.read!(Path.join(generated, file)) == File.read!(Path.join([base, "generated", file]))
end

laws_path = "Elixir/Pilot/Prefix/_laws.lean"
before = File.stream!(Path.join([base, "generated", laws_path])) |> Enum.to_list()
afterwards = File.stream!(Path.join(generated, laws_path)) |> Enum.to_list()

[ins: ["public import PrefixDepth\n"], ins: ["meta import PrefixDepth\n"]] =
  List.myers_difference(before, afterwards) |> Keyword.delete(:eq)

# Check that the supplemental declarations are in this fresh Lean export.
# This inventory check has no authority to validate their statements or proofs.
wanted = ~w(unfoldOnce twoUnfoldings oneInsufficient)

{_, _, found} =
  File.stream!(export, :line)
  |> Enum.reduce({nil, %{}, []}, fn line, {parent, names, found} = state ->
    case JSON.decode!(line) do
      %{"in" => id, "str" => %{"pre" => 0, "str" => "PrefixDepth"}} ->
        {id, names, found}

      %{"in" => id, "str" => %{"pre" => ^parent, "str" => name}} ->
        {parent, Map.put(names, id, name), found}

      %{"thm" => %{"name" => id}} ->
        if names[id] in wanted, do: {parent, names, [names[id] | found]}, else: state

      _ ->
        state
    end
  end)

true = Enum.sort(found) == Enum.sort(wanted)

summary = %{
  source_sha256: hash.(File.read!(Path.join(__DIR__, "depth/PrefixDepth.lean"))),
  generated_postlude_sha256: hash.(File.read!(Path.join(generated, "PrefixDepth.lean"))),
  export_sha256: hash.(File.read!(export)),
  theorems: Enum.map(wanted, &("PrefixDepth." <> &1)),
  unchanged: unchanged
}

File.write!(Path.join(out, "summary.json"), :json.format(summary), [:exclusive])
IO.puts(JSON.encode!(summary))
