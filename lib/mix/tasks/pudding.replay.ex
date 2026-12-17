defmodule Mix.Tasks.Pudding.Replay do
  use Mix.Task

  @shortdoc "Reproduce a pinned review and recheck its export with six Lean checkers"
  @moduledoc """
  Replay a retained review against the current trusted precompiled build.

      mix pudding.replay --plan PLAN --pin SHA256 --bundle DIRECTORY --id BUNDLE_ID

  Obtain both pins independently of the proposed change. The local Linux
  toolchain needs bubblewrap. Set PUDDING_CHECK_IMAGE to a trusted, already
  installed image ID to run the independent check in Docker. Use --json for
  the checker log and observation. Never use this to authorize arbitrary code.
  """

  @requirements ["loadpaths --no-compile"]

  @impl Mix.Task
  def run(args), do: Pudding.CLI.run(:replay, args)
end
