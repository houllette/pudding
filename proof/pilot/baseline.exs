# A protected CI comparison, with no call into Pudding itself.
# Run from a compiled, trusted host with mix run --no-start --no-compile.
[plan_path, pin, out | replay] = System.argv()
digest = fn bytes -> :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower) end
bytes = File.read!(plan_path)
^pin = digest.(bytes)
plan = JSON.decode!(bytes)
out = Path.expand(out)
runner = Path.expand("../../priv/review/direct.exs", __DIR__)
lynx = Application.app_dir(:lynx, "ebin")

inputs =
  for {dest, spec} <- plan["inputs"] do
    data = File.read!(Path.expand(spec["path"], Path.dirname(plan_path)))
    true = digest.(data) == spec["sha256"]
    {dest, data}
  end

beams =
  for name <- plan["beams"] ++ plan["controls"] do
    path = :code.where_is_file(String.to_charlist(name <> ".beam"))
    {"beam/" <> name <> ".beam", File.read!(path)}
  end

files = [{"plan.json", bytes} | inputs ++ beams]

if replay == [] do
  File.mkdir!(out)
  File.mkdir!(Path.join(out, "beam"))

  for {name, data} <- files do
    path = Path.join(out, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, data)
  end

  {_, 0} =
    System.cmd("timeout", ["600", "elixir", "-pa", lynx, "-pa", Path.join(out, "beam"), runner],
      cd: out,
      into: IO.stream()
    )

  for {module, hash} <- plan["definitions"] do
    file = Path.join([out, "generated", String.replace(module, ".", "/") <> ".lean"])
    ^hash = digest.(File.read!(file))
  end
end

export = Path.join(out, "proof.ndjson")

seal =
  [
    {"export", File.read!(export)},
    {"driver", File.read!(runner)},
    {"lock", File.read!("mix.lock")} | files
  ]
  |> Enum.map(fn {name, data} -> [name, digest.(data)] end)
  |> Enum.sort()
  |> JSON.encode!()
  |> digest.()

case replay do
  [] ->
    IO.puts("Baseline ID #{seal}")

  [^seal] ->
    checker = Path.expand("../../priv/review/replay.sh", __DIR__)
    {_, 0} = System.cmd("sh", [checker, export], into: IO.stream())

  [_other] ->
    raise "baseline evidence changed"
end
