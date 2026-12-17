defmodule ArchivePath.Laws do
  @moduledoc """
  Accepted full-domain obligations. Proof sources live under proof/validator;
  verification requires its shared checked postlude. These are direct Lynx
  feasibility artifacts, never Pudding product receipts.
  """
  alias Pudding.Contracts.PathPolicy

  @spec binary_contract(input :: binary()) :: true
  def binary_contract(input) do
    unless binary_contract_requires(input), do: raise(ArgumentError, "requires returned false")
    unless binary_contract_ensures(input), do: raise("expects returned false")
    true
  end

  def binary_contract_requires(input), do: is_binary(input)

  def binary_contract_ensures(input),
    do: ArchivePath.Fixed.validate(input) === PathPolicy.expected(input)

  defp binary_contract_law do
    %{
      name: {:binary_contract, [Lynx.var(:input)]},
      requires: :binary_contract_requires,
      ensures: :binary_contract_ensures,
      proof: "exact ArchivePathProof.binary_contract input requires"
    }
  end

  @spec nonbinary_wrapper(input :: term()) :: true
  def nonbinary_wrapper(input) do
    unless nonbinary_wrapper_requires(input), do: raise(ArgumentError, "requires returned false")
    unless nonbinary_wrapper_ensures(input), do: raise("expects returned false")
    true
  end

  def nonbinary_wrapper_requires(input), do: not is_binary(input)

  def nonbinary_wrapper_ensures(input),
    do: ArchivePath.Fixed.validate(input) === {:error, :not_binary}

  defp nonbinary_wrapper_law do
    %{
      name: {:nonbinary_wrapper, [Lynx.var(:input)]},
      requires: :nonbinary_wrapper_requires,
      ensures: :nonbinary_wrapper_ensures,
      proof: "exact ArchivePathProof.nonbinary_wrapper input requires"
    }
  end

  def laws, do: [binary_contract_law(), nonbinary_wrapper_law()]
end

defmodule ArchivePath.VulnerableLaws do
  @moduledoc "The same full binary obligation for the intentionally vulnerable implementation."
  alias Pudding.Contracts.PathPolicy

  @spec binary_contract(input :: binary()) :: true
  def binary_contract(input) do
    unless binary_contract_requires(input), do: raise(ArgumentError, "requires returned false")
    unless binary_contract_ensures(input), do: raise("expects returned false")
    true
  end

  def binary_contract_requires(input), do: is_binary(input)

  def binary_contract_ensures(input),
    do: ArchivePath.Vulnerable.validate(input) === PathPolicy.expected(input)

  defp binary_contract_law do
    %{
      name: {:binary_contract, [Lynx.var(:input)]},
      requires: :binary_contract_requires,
      ensures: :binary_contract_ensures,
      proof: "rfl"
    }
  end

  def laws, do: [binary_contract_law()]
end
