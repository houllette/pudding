# Compile the unmodified fixed Hex sources as study inputs, outside Mix's
# dependency graph. The root dev build already provides both required libraries.
[archive, out] = System.argv()
hash = fn bytes -> :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower) end
data = File.read!(archive)
true = hash.(data) == "1b1dd72aa0643c3387cbe4751eb98fa1a981ee5e0febdca545bbf509523b01d9"
{:ok, [{_, packed}]} = :erl_tar.extract({:binary, data}, [:memory, files: [~c"contents.tar.gz"]])
{:ok, sources} = :erl_tar.extract({:binary, packed}, [:compressed, :memory])

lib = Path.expand("_build/dev/lib")
File.mkdir!(out)
File.mkdir!(Path.join(out, "ebin"))

for {path, bytes} <- sources,
    name = to_string(path),
    name == "src/absinthe_parser.yrl" or
      (String.starts_with?(name, "lib/") and Path.extname(name) == ".ex") do
  false = ".." in Path.split(name)
  dest = Path.join(out, name)
  File.mkdir_p!(Path.dirname(dest))
  File.write!(dest, bytes, [:exclusive])
end

File.cd!(out)
{:ok, erl} = :yecc.file(~c"src/absinthe_parser.yrl")

{:ok, :absinthe_parser} =
  :compile.file(erl, [:debug_info, :warnings_as_errors, :report, outdir: ~c"ebin"])

paths = for dep <- ~w(nimble_parsec telemetry), do: Path.join([lib, dep, "ebin"])

args =
  ["--warnings-as-errors"] ++
    Enum.flat_map(paths, &["-pa", &1]) ++ ["-pa", "ebin", "-o", "ebin", "lib"]

{_, 0} = System.cmd("elixirc", args, into: IO.stream())

modules = [
  Absinthe.Utils,
  Absinthe.Adapter.LanguageConventions,
  Absinthe.Blueprint.Input,
  Absinthe.Blueprint.Input.Integer,
  Absinthe.Phase.Document.Validation.RepeatableDirectives,
  Absinthe.Phase.Document.Validation.NoFragmentCycles,
  Absinthe.Phase.Document.Validation.UniqueOperationNames,
  Absinthe.Phase.Document.Validation.Result,
  Absinthe.Phase.Schema,
  Absinthe.Phase.Document.Arguments.Parse,
  Absinthe.Phase.Document.Variables.Coerce,
  Absinthe.Resolution.Projector
]

inputs =
  for module <- modules,
      file <- [
        "lib/" <> Macro.underscore(module) <> ".ex",
        "ebin/" <> Atom.to_string(module) <> ".beam"
      ],
      into: %{},
      do: {file, hash.(File.read!(file))}

File.write!(
  "inputs.json",
  :json.format(%{
    release: "https://hex.pm/packages/absinthe/1.14.2",
    tar_sha256: hash.(data),
    files: inputs
  }),
  [:exclusive]
)

IO.puts("Compiled Absinthe 1.14.2 in #{out}")
