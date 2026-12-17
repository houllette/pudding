# Local qualification of trusted fixtures. Invoke with elixir from the repository root.
# Never use the pins or runner from an untrusted proposed change.
Code.prepend_path(Path.expand("../../_build/dev/lib/pudding/ebin", __DIR__))

defmodule Pilot.Run do
  @moduledoc false
  @root Path.expand("../..", __DIR__)
  @archive Path.join(@root, "test/fixtures/projects/archive_path")
  @baseline Path.join(__DIR__, "baseline.exs")
  @kernels ["Lean paranoid", "lean4lean", "nanoda", "con-leche", "con-ron", "Lean default"]

  def run(out, tar, independent) do
    File.mkdir!(out)
    study = Path.join(out, "study")
    ebin = Path.join(study, "ebin")
    script(["proof/pilot/absinthe/extract.exs", tar, study], out, "extract")
    pins = File.read!(Path.join(__DIR__, "pins.sha256")) |> String.split("\n", trim: true)

    5 = length(pins)

    cases =
      for line <- pins, into: %{} do
        [pin, relative] = String.split(line, "  ")
        plan = Path.join(__DIR__, relative)
        name = Path.dirname(relative)
        host = host(name, ebin)
        {name, compare(host, name, plan, pin, out, independent)}
      end

    true = Enum.sort(Map.keys(cases)) == ~w(absinthe archive bandit budget plug)

    command(
      {@root, "dev"},
      ["run", "--no-start", "--no-compile", "proof/pilot/bandit/caller.exs"],
      out,
      "caller"
    )

    script(["-pa", ebin, "proof/pilot/visits.exs", out], out, "visits")
    script(["-pa", ebin, "proof/pilot/absinthe/directives.exs", study], out, "directives")
    script(["-pa", ebin, "proof/pilot/absinthe/regressions.exs", study], out, "regressions")
    diagnostic(out, ebin, independent)
    File.write!(Path.join(out, "summary.json"), :json.format(cases))
  end

  defp host("archive", _ebin), do: {@archive, "prod"}
  defp host("absinthe", ebin), do: {:study, ebin}
  defp host(_name, _ebin), do: {@root, "dev"}

  defp diagnostic(out, ebin, independent) do
    dir = Path.join(out, "diagnostic")
    paths = ["_build/dev/lib/pudding/consolidated", "_build/dev/lib/lynx/ebin", ebin]
    flags = Enum.flat_map(paths, &["-pa", &1])
    script(flags ++ ["proof/pilot/diagnostic/run.exs", dir, ebin], out, "diagnostic")

    if independent do
      export = Path.join(dir, "proof.ndjson")
      %{"export_sha256" => sha} = JSON.decode!(File.read!(Path.join(dir, "summary.json")))
      {log, status} = System.cmd("sh", ["priv/review/replay.sh", export], stderr_to_stdout: true)
      File.write!(Path.join(dir, "checker.log"), log, [:exclusive])
      0 = status
      {:ok, check} = Pudding.Recheck.check(log, sha)
      File.write!(Path.join(dir, "checker.json"), JSON.encode!(check), [:exclusive])
      IO.puts("diagnostic independent check passed")
    end
  end

  defp script(args, dir, name) do
    {log, status} = System.cmd("elixir", args, cd: @root, stderr_to_stdout: true)
    File.write!(Path.join(dir, name <> ".log"), log, [:exclusive])
    IO.puts("#{name} (exit #{status})")
    if status != 0, do: raise(log)
  end

  defp compare(host, name, plan, pin, out, independent) do
    dir = Path.join(out, name)
    File.mkdir!(dir)
    direct = Path.join(dir, "direct")
    bundle = Path.join(dir, "review")
    base_args = ["run", "--no-start", "--no-compile", @baseline, plan, pin, direct]
    args = ["--plan", plan, "--pin", pin, "--json"]

    {base, direct_ms} = command(host, base_args, dir, "direct")
    [_, seal] = Regex.run(~r/Baseline ID ([a-f0-9]{64})/, base)
    guard = Path.join(__DIR__, "guard.exs")

    check = [
      "run",
      "--no-start",
      "--no-compile",
      guard,
      plan,
      pin,
      Path.join(direct, "generated")
    ]

    {_, guard_ms} = command(host, check, dir, "guard")

    {raw, review_ms} =
      command(host, ["pudding.review" | args] ++ ["--out", bundle], dir, "review")

    %{"review" => %{"metadata" => report, "id" => id}} = JSON.decode!(raw)

    actual =
      :crypto.hash(:sha256, File.read!(Path.join(direct, "proof.ndjson")))
      |> Base.encode16(case: :lower)

    ^actual = report["export_sha256"]
    "unknown" = report["observation"]["outcome"]
    ["Elixir." <> _ | _] = report["observation"]["required_claims"]
    true = report["observation"]["required_claims"] == report["observation"]["established_claims"]

    replay_args = ["pudding.replay" | args] ++ ["--bundle", bundle, "--id", id]
    File.write!(Path.join(dir, "replay.txt"), recipe(host, replay_args), [:exclusive])

    replay =
      if independent do
        {log, check_ms} = command(host, base_args ++ [seal], dir, "check-direct")
        {:ok, direct_check} = Pudding.Recheck.check(log, actual)

        {checked, replay_ms} = command(host, replay_args, dir, "replay")
        %{"sha256" => ^actual, "id" => ^id, "kernels" => @kernels} = data = JSON.decode!(checked)
        true = data["axioms"] == direct_check["axioms"]
        true = data["observation"] == report["observation"]

        data
        |> Map.take(~w(lake check_image kernels axioms))
        |> Map.merge(%{"check_direct_ms" => check_ms, "pudding_replay_ms" => replay_ms})
      else
        "not_run"
      end

    %{
      "plan_sha256" => pin,
      "baseline_id" => seal,
      "bundle_id" => id,
      "export_sha256" => actual,
      "direct_ms" => direct_ms,
      "extra_guard_ms" => guard_ms,
      "review_ms" => review_ms,
      "claims" => report["observation"]["required_claims"],
      "samples" => report["beam_checks"],
      "policy" => report["observation"]["contract"],
      "product_outcome" => report["observation"]["outcome"],
      "independent" => replay
    }
  end

  defp invocation({:study, ebin}, args) do
    setup = [
      "do",
      "run",
      "--no-start",
      "--no-compile",
      "proof/pilot/absinthe/load.exs",
      ebin,
      "+"
    ]

    {@root, "dev", setup ++ args}
  end

  defp invocation({cwd, env}, args), do: {cwd, env, args}

  defp recipe(host, args) do
    {cwd, env, args} = invocation(host, args)
    quote_arg = fn arg -> "'" <> String.replace(arg, "'", "'\\''") <> "'" end
    "(cd #{quote_arg.(cwd)} && MIX_ENV=#{env} mix #{Enum.map_join(args, " ", quote_arg)})\n"
  end

  defp command(host, args, dir, name) do
    {cwd, env, args} = invocation(host, args)

    {us, {log, status}} =
      :timer.tc(fn ->
        System.cmd("mix", args, cd: cwd, env: [{"MIX_ENV", env}], stderr_to_stdout: true)
      end)

    path = Path.join(dir, name <> ".log")
    File.write!(path, log, [:exclusive])
    IO.puts("#{Path.basename(dir)} #{name} #{div(us, 1000)} ms (exit #{status})")
    if status != 0, do: raise("See #{path}\n" <> String.slice(log, 0, 1000))
    {log, div(us, 1000)}
  end
end

[out, tar | flags] = System.argv()
true = flags in [[], ["--independent"]]
Pilot.Run.run(Path.expand(out), Path.expand(tar), flags != [])
