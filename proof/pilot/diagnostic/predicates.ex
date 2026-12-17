defmodule Pilot.Diagnostic do
  @moduledoc """
  Candidate contract for the large-integer branch of the fixed Absinthe
  formatter. The limit is on magnitude before formatting, excluding the sign.
  """
  alias Absinthe.Blueprint.Input

  @limit 10 ** 100

  @spec large(input :: term()) :: boolean()
  def large(input), do: is_integer(input) and (input >= @limit or input <= -@limit)

  @spec abbreviated(input :: integer()) :: boolean()
  def abbreviated(input) do
    Input.inspect(%Input.Integer{value: input}) === "<integer of more than 100 digits>"
  end
end
