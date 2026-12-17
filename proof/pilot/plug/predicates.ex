defmodule Pilot.Escape do
  @moduledoc """
  Candidate byte substitution for HTML text. No Unicode normalization or
  claim about the surrounding renderer, HTML attributes, script or URLs.
  """

  @spec binary(input :: term()) :: boolean()
  def binary(input), do: is_binary(input)

  @spec string_exact(input :: binary()) :: boolean()
  def string_exact(input), do: Plug.HTML.html_escape(input) === expected(input)

  @spec iodata_exact(input :: binary()) :: boolean()
  def iodata_exact(input) do
    IO.iodata_to_binary(Plug.HTML.html_escape_to_iodata(input)) === expected(input)
  end

  # Synthetic composition with no interpolation into tag names or attributes.
  @spec segments(left :: term(), selected :: term(), right :: term()) :: boolean()
  def segments(left, selected, right),
    do: is_binary(left) and is_binary(selected) and is_binary(right)

  @spec highlight(left :: binary(), selected :: binary(), right :: binary()) :: binary()
  def highlight(left, selected, right) do
    Plug.HTML.html_escape(left) <>
      "<mark>" <>
      Plug.HTML.html_escape(selected) <>
      "</mark>" <> Plug.HTML.html_escape(right)
  end

  @spec highlight_exact(left :: binary(), selected :: binary(), right :: binary()) :: boolean()
  def highlight_exact(left, selected, right) do
    highlight(left, selected, right) ===
      expected(left) <> "<mark>" <> expected(selected) <> "</mark>" <> expected(right)
  end

  @spec expected(input :: binary()) :: binary()
  def expected(<<>>), do: <<>>
  def expected(<<byte, rest::binary>>), do: replacement(byte) <> expected(rest)

  defp replacement(?&), do: "&amp;"
  defp replacement(?<), do: "&lt;"
  defp replacement(?>), do: "&gt;"
  defp replacement(?"), do: "&quot;"
  defp replacement(?'), do: "&#39;"
  defp replacement(byte), do: <<byte>>
end
