defmodule Pudding.CLI do
  @moduledoc false
  alias Pudding.Review

  @unsupported [
    :unsupported_plan,
    :lynx_dependency_required,
    :unapproved_debug_backend_or_compile_info,
    :missing_or_malformed_debug_info,
    :unsupported_debug_data,
    :unsupported_compiler_directive
  ]

  @spec run(action :: :review | :replay, args :: [String.t()]) :: :ok
  def run(action, args) do
    options = options!(action, args)

    case request(action, options) do
      {:ok, result} ->
        if options[:json], do: info(JSON.encode!(result)), else: show(action, result)

      {:error, reason} ->
        fail(reason, options[:json])
    end
  end

  defp request(action, options) do
    execute(action, options)
  rescue
    error in [File.Error, ErlangError] -> {:error, {:external_error, Exception.message(error)}}
  end

  defp options!(action, args) do
    required = if action == :review, do: ~w(plan pin out)a, else: ~w(plan pin bundle id)a
    fields = if action == :review, do: required ++ [:against, :previous_id], else: required
    strict = [json: :boolean] ++ Enum.map(fields, &{&1, :string})

    {opts, rest, invalid} = OptionParser.parse(args, strict: strict)

    if rest != [] or invalid != [] or not Enum.all?(required, &(opts[&1] not in [nil, ""])) do
      Mix.raise("Invalid arguments. See mix help pudding.#{action}")
    end

    opts
  end

  defp execute(:review, opts) do
    with {:ok, previous} <- previous(opts),
         {:ok, result} <- Pudding.review(opts[:plan], opts[:pin], opts[:out]) do
      {:ok, format_review(opts, previous, result)}
    end
  end

  defp execute(:replay, opts) do
    Pudding.replay(opts[:plan], opts[:pin], opts[:bundle], opts[:id])
  end

  defp format_review(opts, previous, result) do
    diff = if previous, do: Review.changes(previous, result)

    args = [
      "--plan",
      opts[:plan],
      "--pin",
      opts[:pin],
      "--bundle",
      opts[:out],
      "--id",
      result["id"]
    ]

    replay = "MIX_ENV=#{Mix.env()} mix pudding.replay " <> Enum.map_join(args, " ", &quote_arg/1)
    %{"review" => result, "changes" => diff, "replay" => replay}
  end

  defp quote_arg(value), do: "'" <> String.replace(value, "'", "'\\''") <> "'"

  defp previous(opts) do
    case {opts[:against], opts[:previous_id]} do
      {nil, nil} -> {:ok, nil}
      {dir, id} when is_binary(dir) and is_binary(id) -> Pudding.load(dir, id)
      _ -> Mix.raise("Provide both --against and --previous-id")
    end
  end

  @spec fail(reason :: term(), json :: boolean() | nil) :: no_return()
  defp fail(reason, json) do
    kind = if is_tuple(reason), do: elem(reason, 0), else: reason
    outcome = if kind in @unsupported, do: "unsupported", else: "unknown"

    detail =
      if kind == :lynx_dependency_required,
        do: "This proof host needs Lynx 0.4.0.",
        else: inspect(reason)

    if json do
      info(JSON.encode!(%{error: %{outcome: outcome, reason: to_string(kind), detail: detail}}))
    end

    Mix.raise("Review #{outcome}. #{detail}")
  end

  defp show(:replay, result) do
    Mix.shell().info(result["log"])
    Mix.shell().info("Reproduced #{result["id"]}. Product outcome remains unknown.")
  end

  defp show(:review, %{"review" => manifest, "changes" => changes, "replay" => replay}) do
    meta = manifest["metadata"]
    observation = meta["observation"]
    contract = observation["contract"]
    info("#{contract["id"]} (#{contract["state"]} policy, candidate binding)")
    info("Direct Lynx kernel checks passed. Product outcome unknown. No receipt.")
    info("BEAM and tool inputs current at review. Model conformance unassessed.")
    info("Bundle #{manifest["id"]}")
    info("Export #{meta["export_sha256"]}")

    for {name, claim} <- Enum.zip(observation["required_claims"], meta["obligations"]) do
      info("  #{name}  #{claim["requires"]} → #{claim["ensures"]}")
      info("    #{claim["target"]}  #{claim["expectation"]}")
    end

    info("BEAM samples  #{JSON.encode!(meta["beam_checks"])}")

    if meta["partial_fixpoints"] != [] do
      info(
        "Normal return required under partial_fixpoint  #{Enum.join(meta["partial_fixpoints"], ", ")}"
      )
    end

    info("Assumes  #{Enum.join([meta["premise"] | observation["assumptions"]], " • ")}")
    info("Excludes  #{Enum.join(meta["exclusions"], " • ")}")
    if changes, do: info(:json.format(changes)), else: info("No previous review supplied.")
    info("Independent replay pending\n#{replay}")
  end

  defp info(text), do: Mix.shell().info(text)
end
