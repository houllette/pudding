# Finite regressions on a fixed release. Only tiny, in-memory blueprint nodes.
# Run in its own VM so the measured functions have no other callers.
defmodule Pilot.Regressions do
  @moduledoc false
  alias Absinthe.{Blueprint, Phase, Type}
  alias Absinthe.Blueprint.{Document, Input, SourceLocation, TypeReference}
  alias Absinthe.Phase.Document.Arguments.Parse
  alias Absinthe.Phase.Document.Validation.{NoFragmentCycles, Result, UniqueOperationNames}
  alias Absinthe.Phase.Document.Variables.Coerce
  alias Absinthe.Resolution.Projector

  @vertices ~w(A B C)

  def run(dir) do
    %{"files" => files} = JSON.decode!(File.read!(Path.join(dir, "inputs.json")))

    for module <- [
          Projector,
          Phase.Schema,
          Result,
          UniqueOperationNames,
          Parse,
          Coerce,
          NoFragmentCycles
        ] do
      file = "ebin/" <> Atom.to_string(module) <> ".beam"
      path = Path.join(dir, file)
      {:module, ^module} = Code.ensure_loaded(module)
      true = List.to_string(:code.which(module)) == path
      bytes = File.read!(path)
      true = files[file] == Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
      {:ok, {^module, md5}} = :beam_lib.md5(bytes)
      ^md5 = :erlang.get_module_info(module, :md5)
    end

    %{
      "CVE-2026-150367" => observe({Projector, :conditionally_collect, 8}, 1..4, &projection/1),
      "CVE-2026-129750" => observe({Phase.Schema, :set_children, 3}, 1..6, &schema/1),
      "CVE-2026-140444" => observe({Result, :handle_node, 2}, 0..5, &errors/1),
      "CVE-2026-152216" => observe({Enum, :frequencies_by, 2}, names(), &unique/1),
      "CVE-2026-149194" => observe({Coerce, :coerce_tagged, 3}, sizes(), &variables/1),
      "CVE-2026-146746" => observe({NoFragmentCycles, :connect, 3}, 0..511, &cycles/1)
    }
  end

  # Each case asserts its own ordinary behavior and returns the expected
  # count. Check each prefix of the run instead of just the final sum.
  defp observe({module, name, arity} = mfa, cases, check) do
    expected = Enum.map(cases, check)
    session = :trace.session_create(:observe, self(), [])

    try do
      1 = :trace.function(session, mfa, true, [:call_count])

      calls =
        for {input, n} <- Enum.zip(cases, expected), reduce: 0 do
          count ->
            ^n = check.(input)
            total = count + n
            {:call_count, ^total} = :trace.info(session, mfa, :call_count)
            total
        end

      %{cases: length(expected), calls: calls, counted: "#{inspect(module)}.#{name}/#{arity}"}
    after
      :trace.session_destroy(session)
    end
  end

  defp location(i), do: %SourceLocation{line: i, column: 1}
  defp spread(name), do: %Document.Fragment.Spread{name: name}
  defp operation(fields), do: %Document.Operation{name: "Read", type: :query, selections: fields}

  # Two paths reuse one fragment. A skipped spread does not consume it.
  # A cached lookup must preserve the fields without collecting them again.
  defp projection(n) do
    leaf = %Type.Field{identifier: :label, name: "label"}
    parent = %Type.Object{identifier: :item, name: "Item", fields: %{label: leaf}}
    field = %Document.Field{name: "label", schema_node: leaf}
    other = %{field | alias: "other"}

    fragments = %{
      "Label" => %{type_condition: parent, selections: [field]},
      "Other" => %{type_condition: parent, selections: [other]}
    }

    exec = %{schema: nil, fragments: fragments}
    one = spread("Label")
    selection = [%{one | flags: %{skip: true}}] ++ List.duplicate(one, n) ++ [spread("Other")]
    expected = [%{field | parent_type: parent}, %{other | parent_type: parent}]
    {^expected, cache} = Projector.project(selection, parent, [], %{}, exec)
    {^expected, ^cache} = Projector.project(selection, parent, [], cache, exec)
    path = [%{field | parent_type: parent}]
    first = hd(expected)
    {[^first], _} = Projector.project([one], parent, path, cache, exec)
    3
  end

  # Minimal schema callbacks for a recursive field. No parser, resolvers
  # or schema compiler participate in this phase test.
  def context(ctx), do: ctx

  def __absinthe_lookup__(:query) do
    next = %Type.Field{name: "next", identifier: :next, type: :query}
    %Type.Object{name: "Query", identifier: :query, fields: %{next: next}}
  end

  defp schema(depth) do
    type = __absinthe_lookup__(:query)

    fields = fn link ->
      Enum.reduce(1..depth, [], fn i, children ->
        [
          %Document.Field{
            name: "next",
            selections: children,
            source_location: location(i),
            schema_node: link
          }
        ]
      end)
    end

    input = %Blueprint{operations: [operation(fields.(nil))]}
    {:ok, %{operations: [op]}} = Phase.Schema.run(input, schema: __MODULE__)
    true = op == %{operation(fields.(type.fields.next)) | schema_node: type}
    depth + 2
  end

  defp argument(input) do
    %Input.Argument{name: "items", input_value: input, source_location: location(1)}
  end

  defp raw(node), do: %Input.RawValue{content: node}

  # A variable error lives only on the raw side. A normalized leaf has
  # its own error. Both must survive exactly once, even inside lists.
  defp errors(depth) do
    first = %Phase.Error{phase: Result, message: "raw variable"}
    second = %Phase.Error{phase: Result, message: "normalized leaf"}
    variable = %Input.Variable{name: "items", errors: [first]}
    leaf = %Input.Integer{value: 3, errors: [second]}
    start = %Input.Value{raw: raw(variable), normalized: leaf}

    value =
      Enum.reduce(1..depth//1, start, fn _, inner ->
        %Input.Value{
          raw: raw(%Input.List{items: [inner.raw]}),
          normalized: %Input.List{items: [inner]}
        }
      end)

    field = %Document.Field{name: "list", arguments: [argument(value)]}
    input = %Blueprint{operations: [operation([field])]}
    {:error, result} = Result.run(input, result_phase: Phase.Document.Result, jump_phases: false)
    [^first, ^second] = result.execution.validation_errors
    6 + 2 * depth
  end

  defp names, do: for(n <- 0..4, list <- combinations(n), do: list)
  defp combinations(0), do: [[]]
  defp combinations(n), do: for(x <- [nil, "A", "B"], xs <- combinations(n - 1), do: [x | xs])

  defp unique(names) do
    ops =
      for {name, i} <- Enum.with_index(names, 1) do
        %{operation([]) | name: name, source_location: location(i)}
      end

    {:ok, %{operations: checked}} = UniqueOperationNames.run(%Blueprint{operations: ops})
    true = length(checked) == length(ops)

    for {original, result} <- Enum.zip(ops, checked) do
      %{name: name, source_location: loc} = original

      if name != nil and Enum.count(names, &(&1 == name)) > 1 do
        message = ~s(There can only be one operation named "#{name}".)

        [%Phase.Error{phase: UniqueOperationNames, message: ^message, locations: [^loc]}] =
          result.errors

        true = result.name == name and Map.has_key?(result.flags, :duplicate_name)
      else
        ^original = result
      end
    end

    1
  end

  defp sizes, do: for(size <- [0, 1, 3, 6], uses <- 1..3, do: {size, uses})

  # Two definitions with the same name, each used at two types. Distinct
  # coercions produce observably different values even for a shared raw list.
  defp variables({size, uses}) do
    inputs = for i <- 1..2, do: variable_operation(i, size, uses)
    {operations, expected} = Enum.unzip(inputs)
    {:ok, %{operations: checked}} = Parse.run(%Blueprint{operations: operations})
    ^expected = for op <- checked, do: Enum.map(op.selections, &argument_data/1)
    4
  end

  defp argument_data(%{arguments: [arg]}), do: arg.input_value.data

  defp variable_operation(i, size, uses) do
    values = List.duplicate(i, size)
    name = "items"
    coerced = %Input.Coerced{name: name, raw: values, definition_location: location(i)}

    pairs =
      for offset <- [0, 100], j <- 1..uses do
        scalar = %Type.Scalar{
          name: "Number#{offset}",
          parse: fn node -> {:ok, node.value + offset} end
        }

        value = %Input.Value{
          raw: raw(%Input.Variable{name: name}),
          normalized: coerced,
          schema_node: %Type.List{of_type: scalar}
        }

        field = %Document.Field{
          name: "list",
          alias: "list#{i}_#{offset}_#{j}",
          arguments: [argument(value)]
        }

        {field, List.duplicate(i + offset, size)}
      end

    {fields, expected} = Enum.unzip(pairs)
    {%{operation(fields) | name: "Read#{i}"}, expected}
  end

  # Exhaust all directed graphs on three labelled vertices. Reachability by
  # paths of length one through three suffices, independently of Tarjan's DFS.
  defp cycles(mask) do
    possible = for a <- @vertices, b <- @vertices, do: {a, b}

    edges =
      for {pair, bit} <- Enum.with_index(possible), Bitwise.band(mask, 2 ** bit) != 0, do: pair

    targets = fn name -> for {^name, b} <- edges, do: spread(b) end

    fragments =
      for {name, i} <- Enum.with_index(@vertices, 1) do
        %Document.Fragment.Named{
          name: name,
          type_condition: %TypeReference.Name{name: "Item"},
          source_location: location(i),
          selections: targets.(name)
        }
      end

    graph = %Blueprint{fragments: Enum.reverse(fragments)}
    result = NoFragmentCycles.run(graph, validation_result_phase: Result)
    check_components(result, edges, representatives(edges))
    length(@vertices)
  end

  defp representatives(edges) do
    two = for {a, b} <- edges, {^b, c} <- edges, do: {a, c}
    three = for {a, b} <- two, {^b, c} <- edges, do: {a, c}
    paths = edges ++ two ++ three

    for vertex <- @vertices, {vertex, vertex} in paths do
      for other <- @vertices, {vertex, other} in paths, {other, vertex} in paths, do: other
    end
    |> Enum.uniq()
    |> Enum.map(&hd/1)
  end

  defp check_components({:ok, result}, edges, []) do
    positions = result.fragments |> Enum.map(& &1.name) |> Enum.with_index() |> Map.new()
    true = Enum.sort(Map.keys(positions)) == @vertices
    true = Enum.all?(result.fragments, &(&1.errors == []))
    true = Enum.all?(edges, fn {a, b} -> positions[b] < positions[a] end)
  end

  defp check_components({:jump, result, Result}, edges, [_ | _] = expected) do
    actual =
      for fragment <- result.fragments, error <- fragment.errors do
        %{name: name, source_location: loc} = fragment
        %Phase.Error{phase: NoFragmentCycles, locations: [place]} = error
        true = place == Map.take(loc, [:line, :column])

        # A self-loop names its vertex once. Longer messages include the
        # return edge to the first fragment explicitly.
        path = Regex.scan(~r/"([ABC])"/, error.message, capture: :all_but_first) |> List.flatten()
        [^name | _] = path
        ^name = List.last(path)
        cycle = if path == [name], do: [name, name], else: path
        true = Enum.all?(Enum.zip(cycle, tl(cycle)), &(&1 in edges))
        name
      end

    ^expected = actual
  end
end

[study] = System.argv()
report = Pilot.Regressions.run(study)
File.write!(Path.join(study, "regressions.json"), :json.format(report), [:exclusive])
IO.puts("Six finite Absinthe regressions passed on ordinary BEAMs and under call counting")
