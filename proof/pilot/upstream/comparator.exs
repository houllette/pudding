# Minimal public Lynx 0.4.0 + Lean 4.36.0 interoperability probe.
[dir | flags] = System.argv()
true = flags in [[], ["--proposal"]]
File.mkdir!(dir)
Mix.start()
{:ok, _} = Application.ensure_all_started(:lynx)

[{IdentityProbe, beam}] =
  Code.compile_string("""
  defmodule IdentityProbe do
    def holds(x), do: x === x
  end
  """)

law = %{
  name: {:identity, [Lynx.var(:x)]},
  ensures: :holds,
  trust: :kernel,
  proof: "simp [«holds/1», Erlang.erlang.«=:=/2»]"
}

reports = Lynx.verify(beam, [law], cache: false, export: Path.join(dir, "identity.ndjson"))
true = Enum.all?(reports, &(&1.status == :ok and not &1.cached and &1.diagnostics == []))
["identity/1"] = for r <- reports, t <- r.theorems, do: t.name
IO.puts("Lynx verified identity/1 without a cache hit")

File.write!(
  Path.join(dir, "comparator.json"),
  JSON.encode!(%{
    challenge_module: "Elixir.IdentityProbe._laws",
    solution_module: "Elixir.IdentityProbe._laws",
    theorem_names: ["Elixir.IdentityProbe._laws.«identity/1»"],
    permitted_axioms: ["propext", "Quot.sound", "Classical.choice"]
  })
)

# Only for a separate upstream checkout with the proposed patch applied.
# Both solutions are valid kernel proofs. Only one has the challenge's type.
if flags == ["--proposal"] do
  other = "exact Eq.trans (Eq.refl («holds/1» x)) (by simp [«holds/1», Erlang.erlang.«=:=/2»])"

  exports =
    for {name, request} <- [
          {"challenge", law},
          {"alternative", %{law | proof: other}},
          {"changed", Map.put(law, :requires, :holds)}
        ] do
      path = Path.join(dir, name <> ".ndjson")
      results = Lynx.verify(beam, [request], export: {:comparator, path})
      true = Enum.all?(results, &(&1.status == :ok and not &1.cached and &1.diagnostics == []))
      ["identity/1"] = for r <- results, t <- r.theorems, do: t.name
      sha = Base.encode16(:crypto.hash(:sha256, File.read!(path)), case: :lower)
      IO.puts("#{sha}  #{name}.ndjson")
      sha
    end

  3 = length(Enum.uniq(exports))
end
