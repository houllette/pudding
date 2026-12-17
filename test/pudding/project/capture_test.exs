defmodule Pudding.Project.CaptureTest do
  use ExUnit.Case, async: true

  alias Pudding.Project.Capture

  @tag :tmp_dir
  test "a compiler path left by another dependency checkout cannot select the review model", %{
    tmp_dir: dir
  } do
    lynx = Mix.Project.deps_paths()[:lynx]
    assert {:ok, ^lynx} = Capture.lynx_root()
    assert {:error, :lynx_build_path_mismatch} = Capture.check_root(dir)
  end

  @tag :tmp_dir
  test "a missing, duplicated or differently named module is rejected before the proof", %{
    tmp_dir: dir
  } do
    file = :code.which(Capture) |> List.to_string()
    name = Atom.to_string(Capture)
    root = Path.dirname(file)
    assert {:ok, bytes} = Capture.read(name, [root])
    assert bytes == File.read!(file)
    assert {:error, {:missing_beam, ^name}} = Capture.read(name, [dir])
    File.cp!(file, Path.join(dir, name <> ".beam"))
    assert {:error, {:ambiguous_module, ^name}} = Capture.read(name, [dir, root])
    File.cp!(file, Path.join(dir, "Elixir.Other.beam"))
    assert {:error, {:module_substitution, "Elixir.Other"}} = Capture.read("Elixir.Other", [dir])
  end
end
