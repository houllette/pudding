defmodule Pilot.FieldValue do
  @moduledoc """
  Candidate byte classifier for HTTP field values. This deliberately says
  nothing about field boundaries, header names or protocol-specific rules.
  """

  @spec binary(input :: term()) :: boolean()
  def binary(input), do: is_binary(input)

  @spec exact(input :: binary()) :: boolean()
  def exact(input), do: Bandit.Headers.field_value_valid?(input) === expected(input)

  @spec expected(input :: binary()) :: boolean()
  def expected(<<>>), do: true
  def expected(<<127, _::binary>>), do: false
  def expected(<<9, rest::binary>>), do: expected(rest)
  def expected(<<byte, _::binary>>) when byte < 32, do: false
  def expected(<<_, rest::binary>>), do: expected(rest)
end
