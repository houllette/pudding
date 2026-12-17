defmodule ArchivePath.ProductionQualificationTest do
  use ExUnit.Case, async: true

  alias Pudding.Contracts.PathPolicy

  test "ordinary consumption loads the policy and Lynx" do
    assert Application.spec(:lynx, :vsn) == ~c"0.4.0"
    assert PathPolicy.expected("a/b") === {:ok, ["a", "b"]}
  end
end
