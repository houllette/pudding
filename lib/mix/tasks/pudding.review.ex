defmodule Mix.Tasks.Pudding.Review do
  use Mix.Task

  @shortdoc "Review a pinned set of direct Lynx claims on a trusted precompiled build"
  @moduledoc """
  Run in the same Mix environment that compiled the target, with a direct
  Lynx dependency. The plan pin must be supplied from a protected source.

      mix pudding.review --plan PLAN --pin SHA256 --out NEW_DIRECTORY

  Add both --against OLD_DIRECTORY and --previous-id OLD_ID to show a diff.
  Use --json to print the full manifest, including digests and a replay command.
  Treat the project, plans, proofs, dependencies and build tooling as executable
  code. This task is for a trusted operator. A zero exit means review checks
  passed. It never signifies product proof approval.
  """

  @requirements ["loadpaths --no-compile"]

  @impl Mix.Task
  def run(args), do: Pudding.CLI.run(:review, args)
end
