defmodule Pilot.Budget do
  @moduledoc """
  Synthetic diagnostic over bytes available before conversion. Both versions
  return identical, bounded output. Only the second explicitly visits each byte.
  """

  @spec binary(input :: term()) :: boolean()
  def binary(input), do: is_binary(input)

  @spec preview(input :: binary()) :: binary()
  def preview(input) when byte_size(input) <= 32, do: input
  def preview(_input), do: "..."

  @spec visits(input :: binary()) :: non_neg_integer()
  def visits(<<>>), do: 0
  def visits(<<_, rest::binary>>), do: 1 + visits(rest)

  @spec eager_preview(input :: binary()) :: binary()
  def eager_preview(input) do
    if visits(input) <= 32, do: input, else: "..."
  end

  @spec accounted(input :: binary()) :: boolean()
  def accounted(input), do: visits(input) === byte_size(input)

  @spec preview_exact(input :: binary()) :: boolean()
  def preview_exact(input) do
    output = preview(input)

    output === eager_preview(input) and byte_size(output) <= 32 and
      output === if(byte_size(input) > 32, do: "...", else: input)
  end
end
