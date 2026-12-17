defmodule ArchivePath.Controls do
  @moduledoc "Deliberately invalid replacements for the full accepted policy."

  @spec reject_all(input :: term()) :: {:error, :invalid_path}
  def reject_all(_input), do: {:error, :invalid_path}

  @spec sanitized(input :: term()) :: {:ok, [binary()]}
  def sanitized(_input), do: {:ok, ["safe"]}
end

defmodule ArchivePath.RejectAllLaws do
  @moduledoc "Safety-only rejection cannot meet useful acceptance."
  alias Pudding.Contracts.PathPolicy

  @spec binary_contract(input :: binary()) :: true
  def binary_contract(input) do
    unless binary_contract_requires(input), do: raise(ArgumentError, "requires returned false")
    unless binary_contract_ensures(input), do: raise("expects returned false")
    true
  end

  def binary_contract_requires(input), do: is_binary(input)

  def binary_contract_ensures(input),
    do: ArchivePath.Controls.reject_all(input) === PathPolicy.expected(input)

  def laws do
    [
      %{
        name: {:binary_contract, [Lynx.var(:input)]},
        requires: :binary_contract_requires,
        ensures: :binary_contract_ensures,
        proof: "rfl"
      }
    ]
  end
end

defmodule ArchivePath.SanitizedLaws do
  @moduledoc "Substituted output cannot meet exact component preservation."
  alias Pudding.Contracts.PathPolicy

  @spec binary_contract(input :: binary()) :: true
  def binary_contract(input) do
    unless binary_contract_requires(input), do: raise(ArgumentError, "requires returned false")
    unless binary_contract_ensures(input), do: raise("expects returned false")
    true
  end

  def binary_contract_requires(input), do: is_binary(input)

  def binary_contract_ensures(input),
    do: ArchivePath.Controls.sanitized(input) === PathPolicy.expected(input)

  def laws do
    [
      %{
        name: {:binary_contract, [Lynx.var(:input)]},
        requires: :binary_contract_requires,
        ensures: :binary_contract_ensures,
        proof: "rfl"
      }
    ]
  end
end

defmodule ArchivePath.StrongerPreconditionLaws do
  @moduledoc "Invalid control: validity excludes the malicious inputs from the obligation."
  alias Pudding.Contracts.PathPolicy

  @spec binary_contract(input :: binary()) :: true
  def binary_contract(input) do
    unless binary_contract_requires(input), do: raise(ArgumentError, "requires returned false")
    unless binary_contract_ensures(input), do: raise("expects returned false")
    true
  end

  def binary_contract_requires(input),
    do: is_binary(input) and match?({:ok, _}, PathPolicy.expected(input))

  def binary_contract_ensures(input),
    do: ArchivePath.Vulnerable.validate(input) === PathPolicy.expected(input)

  def laws do
    [
      %{
        name: {:binary_contract, [Lynx.var(:input)]},
        requires: :binary_contract_requires,
        ensures: :binary_contract_ensures,
        proof: "rfl"
      }
    ]
  end
end

defmodule ArchivePath.AdmittedLaws do
  @moduledoc "Forbidden transitive-axiom control, never a valid proof."
  def admitted_ensures(_input), do: false

  def laws do
    [
      %{
        name: {:admitted, [Lynx.var(:input)]},
        ensures: :admitted_ensures,
        proof: """
        have false_helper : False := by sorry
        exact False.elim false_helper
        """
      }
    ]
  end
end
