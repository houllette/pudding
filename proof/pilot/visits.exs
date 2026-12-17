# Run in a separate, fresh VM after ordinary verification. Finite observations
# of named function calls are neither time measurements nor proofs of complexity.
defmodule Pilot.Visits do
  @moduledoc false
  alias Absinthe.Adapter.LanguageConventions, as: Adapter
  alias Pilot.Budget

  def measure do
    trace = :trace.session_create(:visits, self(), [])

    try do
      for n <- [0, 1, 2, 3, 31, 32, 33, 64, 128, 256] do
        %{bytes: n, preview: diagnostics(trace, n), prefix: prefix(trace, n)}
      end
    after
      :trace.session_destroy(trace)
    end
  end

  defp diagnostics(trace, n) do
    input = :binary.copy("1", n)
    expected = if n <= 32, do: input, else: "..."
    calls = {Budget, :visits, 1}
    {^expected, 0} = count(trace, calls, fn -> Budget.preview(input) end)
    {^expected, once} = count(trace, calls, fn -> Budget.eager_preview(input) end)

    {^expected, many} =
      count(trace, calls, fn ->
        revisit(input)
        Budget.preview(input)
      end)

    true = once == n + 1
    true = many == div(n * (n + 3), 2)
    %{direct: 0, eager: once, repeated: many}
  end

  # A third synthetic control. Revisit each nonempty suffix, then discard
  # all counts. Only the two ordinary previews participate in the theorem.
  defp revisit(<<>>), do: :ok

  defp revisit(<<_, rest::binary>> = input) do
    Budget.visits(input)
    revisit(rest)
  end

  defp prefix(trace, n) do
    front = :binary.copy("_", n)
    input = front <> "field"

    {^input, helper_calls} =
      count(trace, {Absinthe.Utils, :trim_double_underscores, 1}, fn ->
        Adapter.to_internal_name(input, :field)
      end)

    {^input, caller_calls} =
      count(trace, {Adapter, :to_internal_name, 2}, fn ->
        Adapter.to_internal_name(input, :field)
      end)

    true = helper_calls == if(n < 2, do: 0, else: div(n, 2) + 1)
    true = caller_calls == if(n < 2, do: 1, else: 2)
    %{trim: helper_calls, adapter: caller_calls}
  end

  defp count(trace, mfa, fun) do
    1 = :trace.function(trace, mfa, true, [:call_count])
    {:call_count, 0} = :trace.info(trace, mfa, :call_count)
    result = fun.()
    {:call_count, total} = :trace.info(trace, mfa, :call_count)
    1 = :trace.function(trace, mfa, false, [:call_count])
    {result, total}
  end
end

[out] = System.argv()
file = Path.join(__DIR__, "budget/predicates.ex")
[{Pilot.Budget, budget}] = Code.compile_string(File.read!(file), "/pudding/inputs/predicates.ex")
{:module, Absinthe.Utils} = Code.ensure_loaded(Absinthe.Utils)

{:module, Absinthe.Adapter.LanguageConventions} =
  Code.ensure_loaded(Absinthe.Adapter.LanguageConventions)

utils = File.read!(:code.which(Absinthe.Utils))
adapter = File.read!(:code.which(Absinthe.Adapter.LanguageConventions))

for {key, name, bytes} <- [
      {"absinthe", "beam/Elixir.Absinthe.Utils.beam", utils},
      {"absinthe", "beam/Elixir.Absinthe.Adapter.LanguageConventions.beam", adapter},
      {"budget", "predicates.beam", budget}
    ] do
  manifest = File.read!(Path.join([out, key, "review", "manifest.json"])) |> JSON.decode!()

  true =
    manifest["files"][name]["sha256"] == Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end

File.write!(Path.join(out, "work.json"), :json.format(Pilot.Visits.measure()), [:exclusive])
IO.puts("Finite call counts agree on ten small, fixed input sizes")
