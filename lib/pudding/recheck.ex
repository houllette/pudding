defmodule Pudding.Recheck do
  @moduledoc false

  @kernels ["Lean paranoid", "lean4lean", "nanoda", "con-leche", "con-ron", "Lean default"]
  @axioms ["propext", "Quot.sound", "Classical.choice"]
  @lake "5.0.0-src+611c117 (Lean version 4.36.0)"

  @spec run(directory :: Path.t(), expected :: String.t()) :: {:ok, map()} | {:error, term()}
  def run(directory, expected) do
    export = Path.join(directory, "proof.ndjson")
    script = Application.app_dir(:pudding, "priv/review/replay.sh")

    case System.cmd("sh", [script, export], cd: directory, stderr_to_stdout: true) do
      {log, 0} -> check(log, expected)
      {_, 124} -> {:error, :timeout}
      {log, _} -> {:error, {:checker_error, String.slice(log, 0, 4096)}}
    end
  end

  @spec check(log :: binary(), expected :: String.t()) :: {:ok, map()} | {:error, term()}
  def check(log, expected) do
    lines = String.split(log, "\n")

    verdicts =
      Enum.filter(
        lines,
        &(String.contains?(&1, " kernel ") and not String.starts_with?(&1, "Running "))
      )

    expected_verdicts = Enum.map(@kernels, &"#{&1} kernel accepts the solution")

    hashes = for <<hash::binary-size(64), "  ", _::binary>> <- lines, do: hash
    versions = for "Lake version " <> version <- lines, do: version

    with [list] <- for("Uses axioms: " <> list <- lines, do: list),
         axioms = Enum.sort(String.split(list, ", ")),
         true <- Enum.sort(verdicts) == Enum.sort(expected_verdicts) and hashes == [expected],
         true <- axioms == Enum.sort(@axioms),
         [@lake] <- versions do
      {:ok,
       %{
         "lake" => @lake,
         "check_image" => System.get_env("PUDDING_CHECK_IMAGE", "native"),
         "kernels" => @kernels,
         "axioms" => axioms,
         "sha256" => expected,
         "log" => log
       }}
    else
      _ -> {:error, :incomplete_independent_check}
    end
  end
end
