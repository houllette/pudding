# A separate invocation of the retained uninstrumented archive BEAMs.
# The caller has already checked the bundle ID and every file.
[dir] = System.argv()

for name <-
      ~w(Elixir.ArchivePath.Fixed Elixir.ArchivePath.Vulnerable Elixir.Pudding.Contracts.PathPolicy) do
  binary = File.read!(Path.join(dir, name <> ".beam"))
  {:ok, {module, md5}} = :beam_lib.md5(binary)
  true = Atom.to_string(module) == name
  {:module, ^module} = Code.ensure_loaded(module)
  true = File.read!(:code.which(module)) == binary
  ^md5 = :erlang.get_module_info(module, :md5)
end

input = ".."
{:ok, [".."]} = ArchivePath.Vulnerable.validate(input)
{:error, :invalid_path} = Pudding.Contracts.PathPolicy.expected(input)
{:error, :invalid_path} = ArchivePath.Fixed.validate(input)
IO.puts("Synthetic violation reproduced on retained uninstrumented BEAMs")
