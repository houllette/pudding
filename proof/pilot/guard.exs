# Optional second protected CI step after baseline.exs. Standalone, no Pudding.
[plan, pin, generated] = System.argv()
digest = fn bytes -> :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower) end
bytes = File.read!(plan)
^pin = digest.(bytes)

{:ok, {Lynx, [compile_info: info]}} = :beam_lib.chunks(:code.which(Lynx), [:compile_info])
expected = Path.join(Mix.Project.deps_paths()[:lynx], "lib/lynx.ex")
if to_string(info[:source]) != expected, do: raise("different Lynx checkout")

relative = String.replace(JSON.decode!(bytes)["module"], ".", "/") <> "/_laws.lean"
pins = File.read!(Path.join(__DIR__, "laws.sha256")) |> String.split("\n", trim: true)
[hash] = for line <- pins, [hash, ^relative] <- [String.split(line, "  ")], do: hash

if digest.(File.read!(Path.join(generated, relative))) != hash,
  do: raise("generated laws changed")

IO.puts("Lynx source and protected generated laws match")
