# Compare a completed, trusted independent run to this development snapshot.
# Deliberately ignores timings, paths and build-specific IDs. Does not run Lean,
# authorize a bundle, or replace retaining the pins for pudding.replay.
Code.prepend_path(Path.expand("../../../../_build/dev/lib/pudding/ebin", __DIR__))

defmodule Pilot.Compare do
  @moduledoc false
  alias Pudding.Project.Manifest

  @claims ~w(plan_sha256 claims policy product_outcome samples export_sha256)
  @checker ~w(axioms kernels lake)

  def run(trial, controls) do
    reference = read(__DIR__, "linux.json")
    cases = read(trial, "summary.json")
    same!(Enum.sort(Map.keys(cases)), Enum.sort(Map.keys(reference["cases"])), "case list")

    for {name, expected} <- reference["cases"] do
      row = Map.fetch!(cases, name)
      dir = Path.join(trial, name)
      same!(Map.take(row, @claims), Map.take(expected, @claims), name)
      compare_pair(dir, row, expected)
    end

    diagnostic = Path.join(trial, "diagnostic")
    law = reference["diagnostic"]
    same!(read(diagnostic, "summary.json"), Map.delete(law, "independent"), "diagnostic")
    check_export(diagnostic, "proof.ndjson", "checker.log", law)
    same!(read(controls, "summary.json"), reference["controls"], "control results")
    same!(read(trial, "work.json"), reference["work"], "call counts")
    compare_study(Path.join(trial, "study"), reference)
    IO.puts("Matched 12 laws, six exports, 14 control outcomes and finite study results.")
  end

  def depth(dir) do
    reference = read(__DIR__, "depth.json")
    summary = Map.delete(reference, "independent")
    same!(read(dir, "summary.json"), summary, "supplementary proof")

    for {file, field} <- [
          {Path.expand("../../absinthe/depth/PrefixDepth.lean", __DIR__), "source_sha256"},
          {Path.join(dir, "generated/PrefixDepth.lean"), "generated_postlude_sha256"}
        ] do
      same!(Manifest.file_digest!(file), summary[field], file)
    end

    check_export(dir, "proof.ndjson", "checker.log", reference)
    IO.puts("Matched the separate adapter equation, two-unfolding result and lower bound.")
  end

  defp compare_pair(dir, %{"independent" => "not_run"}, _expected) do
    raise "Run both drivers with --independent before comparing #{dir}"
  end

  defp compare_pair(dir, row, expected) do
    check_export(dir, "direct/proof.ndjson", "check-direct.log", expected)
    {:ok, manifest} = Pudding.load(Path.join(dir, "review"), row["bundle_id"])
    replay = read(dir, "replay.log")
    sha = expected["export_sha256"]
    metadata = manifest["metadata"]
    same!(metadata["plan_sha256"], expected["plan_sha256"], "plan in #{dir}")
    same!(metadata["beam_checks"], expected["samples"], "BEAM samples in #{dir}")
    same!(manifest["files"]["proof.ndjson"]["sha256"], sha, "bundle export in #{dir}")
    same!(replay["sha256"], sha, "replayed export in #{dir}")
    same!(replay["id"], row["bundle_id"], "replayed ID in #{dir}")
    same!(replay["observation"], metadata["observation"], "observation in #{dir}")
    same!(replay["observation"]["required_claims"], expected["claims"], "laws in #{dir}")
    same!(replay["observation"]["established_claims"], expected["claims"], "coverage in #{dir}")

    same!(
      Map.take(row["independent"], @checker),
      Map.take(expected["independent"], @checker),
      dir
    )

    {:ok, report} = Pudding.Recheck.check(replay["log"], sha)
    same!(Map.take(report, @checker), Map.take(expected["independent"], @checker), dir)
  end

  defp check_export(dir, file, log, expected) do
    sha = Manifest.file_digest!(Path.join(dir, file))
    same!(sha, expected["export_sha256"], "export in #{dir}")
    {:ok, report} = Pudding.Recheck.check(File.read!(Path.join(dir, log)), sha)
    same!(Map.take(report, @checker), Map.take(expected["independent"], @checker), dir)
  end

  defp compare_study(dir, ref) do
    same!(read(dir, "regressions.json"), ref["regressions"], "phase regressions")
    directives = read(dir, "directives.json")
    inputs = read(dir, "inputs.json")
    phase = "ebin/" <> directives["phase"] <> ".beam"
    same!(directives["phase_beam_sha256"], inputs["files"][phase], "directive module")

    same!(
      Map.delete(directives, "phase_beam_sha256"),
      Map.delete(ref["directives"], "phase_beam_sha256"),
      "directive checks"
    )

    same!(inputs["tar_sha256"], ref["release"]["tar_sha256"], "Hex archive")

    same!(
      Enum.sort(Map.keys(inputs["files"])),
      Enum.sort(Map.keys(ref["release"]["files"])),
      "study files"
    )

    for {file, sha} <- inputs["files"] do
      same!(Manifest.file_digest!(Path.join(dir, file)), sha, file)
      if Path.extname(file) == ".ex", do: same!(sha, ref["release"]["files"][file], file)
    end
  end

  defp read(dir, file), do: Path.join(dir, file) |> File.read!() |> JSON.decode!()

  defp same!(actual, expected, label) do
    unless actual === expected, do: raise("Snapshot mismatch for #{label}")
  end
end

case System.argv() do
  [trial, controls] ->
    Pilot.Compare.run(trial, controls)

  [trial, controls, depth] ->
    Pilot.Compare.run(trial, controls)
    Pilot.Compare.depth(depth)

  _ ->
    raise "Usage: elixir compare.exs TRIAL CONTROLS [DEPTH]"
end
