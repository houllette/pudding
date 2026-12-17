defmodule Foundation.Laws do
  @moduledoc "Universal tuple-swap involution."

  def involution(left, right) do
    unless involution_ensures(left, right), do: raise("expects returned false")
    true
  end

  def involution_ensures(left, right),
    do: Foundation.Pair.swap(Foundation.Pair.swap({left, right})) === {left, right}

  def laws do
    [
      %{
        name: {:involution, [Lynx.var(:left), Lynx.var(:right)]},
        ensures: :involution_ensures,
        proof: """
        simp [«involution_ensures/2», Foundation.Pair.«swap/1», Erlang.erlang.«=:=/2»]
        """
      }
    ]
  end
end

defmodule Foundation.AdmittedLaws do
  @moduledoc "Forbidden axiom control."

  def admitted_ensures(_input), do: false

  def laws do
    [%{name: {:admitted, [Lynx.var(:input)]}, ensures: :admitted_ensures, proof: "sorry"}]
  end
end

defmodule Foundation.FalseLaws do
  @moduledoc "Deliberately false control for a single tuple swap."

  def unchanged(left, right) do
    unless unchanged_ensures(left, right), do: raise("expects returned false")
    true
  end

  def unchanged_ensures(left, right), do: Foundation.Pair.swap({left, right}) === {left, right}

  def laws do
    [
      %{
        name: {:unchanged, [Lynx.var(:left), Lynx.var(:right)]},
        ensures: :unchanged_ensures,
        proof: "rfl"
      }
    ]
  end
end
