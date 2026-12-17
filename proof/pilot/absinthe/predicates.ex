defmodule Pilot.Prefix do
  @moduledoc """
  Byte-level specification of the published Absinthe name splitter.
  Remove whole leading underscore pairs, preserving every other byte.
  """
  alias Absinthe.Adapter.LanguageConventions
  alias Absinthe.Utils

  @spec binary(input :: term()) :: boolean()
  def binary(input), do: is_binary(input)

  @spec exact(input :: binary()) :: boolean()
  def exact(input), do: Utils.split_double_underscores(input) === reference(input)

  @spec reference(input :: binary()) :: {binary(), binary()}
  def reference(<<95, 95, rest::binary>>) do
    {front, suffix} = reference(rest)
    {"__" <> front, suffix}
  end

  def reference(input), do: {"", input}

  @spec progress(input :: binary()) :: boolean()
  def progress(input) do
    {prefix, suffix} = Utils.split_double_underscores(input)

    prefix <> suffix === input and
      case suffix do
        "__" <> _ -> false
        _ -> true
      end
  end

  @spec converted(input :: binary()) :: boolean()
  def converted(input) do
    {prefix, suffix} = Utils.split_double_underscores(input)
    result = LanguageConventions.to_internal_name(input, :field)

    result === prefix <> Utils.underscore(suffix) and
      byte_size(result) <= 2 * byte_size(input)
  end
end
