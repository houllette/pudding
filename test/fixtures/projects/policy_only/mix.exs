defmodule PolicyOnly.MixProject do
  use Mix.Project

  def project do
    [
      app: :policy_only,
      version: "0.1.0",
      elixir: "~> 1.20",
      deps: [{:pudding, path: "../../../.."}]
    ]
  end
end
