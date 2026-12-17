alias ArchivePath.{Fixed, Laws, Vulnerable}
alias Pudding.Contracts.PathPolicy

nonbinaries = [nil, [], 1, :ok, {:ok, []}, <<1::1>>]
binaries = ["", "a/b", "..", ".", "/", ".foo", "a/..", "a//b", "a/.", "a/", <<0>>, <<255>>]

for input <- nonbinaries do
  true = Laws.nonbinary_wrapper_requires(input)
  true = Laws.nonbinary_wrapper_ensures(input)
  false = Laws.binary_contract_requires(input)
end

for input <- binaries do
  true = Laws.binary_contract_requires(input)
  true = Laws.binary_contract_ensures(input)
  false = Laws.nonbinary_wrapper_requires(input)
end

# Separate uninstrumented synthetic control, outside the fixed theorem inventory.
{:ok, [".."]} = Vulnerable.validate("..")
{:error, :invalid_path} = Fixed.validate("..")
{:error, :invalid_path} = PathPolicy.expected("..")
%{"binaries" => length(binaries), "nonbinaries" => length(nonbinaries), "synthetic_control" => 1}
