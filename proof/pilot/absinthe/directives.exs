# Bounded regression on one published, fixed validation phase. No parser,
# schema engine or network. Always compare with an ordinary run before tracing.
defmodule Pilot.Directives do
  @moduledoc false
  alias Absinthe.Blueprint.{Directive, Document.Field, SourceLocation}
  alias Absinthe.Phase.Document.Validation.RepeatableDirectives, as: Phase

  @kinds [:alpha, :beta, :repeatable, :unresolved]
  @group {Enum, :frequencies_by, 2}
  @check {Phase, :check_duplicates, 2}

  def run(dir) do
    {:module, Phase} = Code.ensure_loaded(Phase)
    file = "ebin/" <> Atom.to_string(Phase) <> ".beam"
    path = Path.join(dir, file)
    true = List.to_string(:code.which(Phase)) == path
    bytes = File.read!(path)
    {:ok, {Phase, md5}} = :beam_lib.md5(bytes)
    ^md5 = :erlang.get_module_info(Phase, :md5)

    cases = for size <- 0..4, kinds <- lists(size), do: field(kinds)
    nested = %{field([:alpha]) | selections: [field([:alpha]), field([:beta, :beta])]}
    inputs = cases ++ [nested]
    expected = Enum.map(inputs, &reference/1)
    ^expected = Enum.map(inputs, &validate/1)
    trace = :trace.session_create(:directives, self(), [])

    try do
      for mfa <- [@group, @check], do: 1 = :trace.function(trace, mfa, true, [:call_count])

      totals =
        for {input, ordinary} <- Enum.zip(inputs, expected), reduce: {0, 0} do
          {groups, checks} ->
            ^ordinary = validate(input)
            fields = [input | input.selections]
            groups = groups + Enum.count(fields, &(&1.directives != []))
            checks = checks + Enum.sum_by(fields, &nonrepeatable/1)
            {:call_count, ^groups} = :trace.info(trace, @group, :call_count)
            {:call_count, ^checks} = :trace.info(trace, @check, :call_count)
            {groups, checks}
        end

      {groups, checks} = totals

      %{
        phase: Atom.to_string(Phase),
        phase_beam_sha256: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower),
        flat_fields: length(cases),
        nested_cases: 1,
        nonempty_fields: groups,
        frequencies_by_calls: groups,
        nonrepeatable_directives: checks,
        check_duplicates_calls: checks,
        scope: "finite BEAM checks only"
      }
    after
      :trace.session_destroy(trace)
    end
  end

  defp lists(0), do: [[]]
  defp lists(n), do: for(rest <- lists(n - 1), kind <- @kinds, do: [kind | rest])

  defp field(kinds) do
    directives =
      for {kind, column} <- Enum.with_index(kinds, 1) do
        name = Atom.to_string(kind)

        schema =
          if kind != :unresolved do
            %Absinthe.Type.Directive{
              name: name,
              identifier: kind,
              repeatable: kind == :repeatable
            }
          end

        %Directive{name: name, source_location: SourceLocation.at(1, column), schema_node: schema}
      end

    %Field{name: "field", directives: directives}
  end

  defp nonrepeatable(field), do: Enum.count(field.directives, &(&1.name in ["alpha", "beta"]))

  defp validate(input) do
    {:ok, field} = Phase.run(input)
    observations(field)
  end

  defp observations(field) do
    items =
      for item <- field.directives do
        errors = Enum.map(item.errors, &{&1.phase, &1.message, &1.locations})
        {item.name, item.source_location, item.flags, errors}
      end

    {items, Enum.map(field.selections, &observations/1)}
  end

  # Independent, finite oracle by position and name. Compare each occurrence
  # with its siblings on the same field, including the first occurrence.
  defp reference(field) do
    items =
      for item <- field.directives do
        name = item.name
        place = item.source_location
        same = Enum.count(field.directives, &(&1.name == name))

        if name in ["alpha", "beta"] and same > 1 do
          flags = %{duplicate_directive: Phase, invalid: Phase}
          message = "Directive `#{name}' cannot be applied repeatedly."
          {name, place, flags, [{Phase, message, [place]}]}
        else
          {name, place, %{}, []}
        end
      end

    {items, Enum.map(field.selections, &reference/1)}
  end
end

[dir] = System.argv()
data = Pilot.Directives.run(Path.expand(dir))
File.write!(Path.join(dir, "directives.json"), :json.format(data), [:exclusive])
IO.puts(JSON.encode!(data))
