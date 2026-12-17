defmodule Pudding do
  @moduledoc """
  Reviews direct Lynx security laws from a trusted, compiled Mix project.

  Use a plan and SHA-256 pin supplied by the maintainer. Retain the resulting
  bundle ID outside the proposed change. Replay compares the current build,
  reruns the captured inputs and checks the exact export independently.

  This is a maintainer pilot. It runs code and assumes a trusted workspace,
  toolchain, build and proof sources. It cannot issue product proof receipts.
  """

  alias Pudding.{Plan, Recheck, Review, Verification}
  alias Pudding.Project.{Capture, Manifest}

  @doc "Runs the pinned plan against this build and creates a new evidence directory."
  @spec review(path :: Path.t(), pin :: String.t(), output :: Path.t()) ::
          {:ok, map()} | {:error, term()}
  def review(path, pin, output) do
    if File.exists?(output) do
      {:error, :already_exists}
    else
      workspace(&create(path, pin, output, &1))
    end
  end

  defp create(path, pin, output, dir) do
    with {:ok, capture} <- current(path, pin),
         {:ok, metadata, files} <- verify(capture, dir),
         :ok <- unchanged(path, pin, capture) do
      Manifest.seal(output, metadata, files)
    end
  end

  @doc "Checks the externally retained bundle ID and all named objects."
  @spec load(bundle :: Path.t(), id :: String.t()) :: {:ok, map()} | {:error, term()}
  def load(bundle, id) do
    with {:ok, manifest} <- Manifest.load(bundle),
         true <- manifest["id"] == id,
         %{"format" => "pudding.review/1", "observation" => %{"outcome" => "unknown"}} <-
           manifest["metadata"] do
      {:ok, manifest}
    else
      false -> {:error, :bundle_pin_mismatch}
      {:error, _} = error -> error
      _ -> {:error, :invalid_review}
    end
  end

  @doc """
  Checks the retained ID and the current inputs, reproduces the direct proof
  from the captured bytes, compares every output, then runs Lake's six kernels.
  A changed build or any difference in the fresh export requires a new review.
  """
  @spec replay(path :: Path.t(), pin :: String.t(), bundle :: Path.t(), id :: String.t()) ::
          {:ok, map()} | {:error, term()}
  def replay(path, pin, bundle, id) do
    with {:ok, manifest} <- load(bundle, id),
         {:ok, capture} <- current(path, pin),
         {:ok, captured} <- retained(capture, manifest, bundle) do
      workspace(&recheck(path, pin, bundle, manifest, captured, &1))
    end
  end

  defp recheck(path, pin, bundle, manifest, captured, dir) do
    id = manifest["id"]

    with {:ok, metadata, files} <- verify(captured, dir),
         :ok <- reproduced(manifest, metadata, files),
         {:ok, check} <- Recheck.run(dir, metadata["export_sha256"]),
         :ok <- unchanged(path, pin, captured),
         {:ok, ^manifest} <- load(bundle, id) do
      {:ok, Map.merge(check, %{"id" => id, "observation" => metadata["observation"]})}
    end
  end

  defp current(path, pin) do
    with {:ok, plan, inputs} <- Plan.load(path, pin),
         {:ok, files, context} <- Capture.snapshot(plan, inputs) do
      {:ok, %{plan: plan, files: files, build: context}}
    end
  end

  defp verify(%{plan: plan, files: files, build: context}, dir) do
    with {:ok, direct, results} <- Verification.run(plan, files, dir) do
      all = Map.merge(files, results)
      {:ok, Review.report(plan, context, all, direct), all}
    end
  end

  defp unchanged(path, pin, capture) do
    if current(path, pin) == {:ok, capture}, do: :ok, else: {:error, :inputs_changed}
  end

  defp retained(capture, manifest, bundle) do
    with {:ok, captured} <- read_inputs(capture, manifest["files"], bundle),
         true <- capture.build == manifest["metadata"]["build"] do
      {:ok, captured}
    else
      false -> {:error, :stale_build}
      {:error, _} = error -> error
    end
  end

  defp read_inputs(capture, objects, dir) do
    Enum.reduce_while(capture.files, {:ok, capture}, fn {name, bytes}, {:ok, acc} ->
      with %{"sha256" => hash} <- objects[name],
           {:ok, ^bytes = retained} <- File.read(Path.join([dir, "objects", hash])) do
        {:cont, {:ok, put_in(acc, [:files, name], retained)}}
      else
        _ -> {:halt, {:error, {:stale_input, name}}}
      end
    end)
  end

  defp reproduced(manifest, metadata, files) do
    hashes = Map.new(files, fn {name, bytes} -> {name, Manifest.digest(bytes)} end)
    recorded = Map.new(manifest["files"], fn {name, obj} -> {name, obj["sha256"]} end)

    if hashes == recorded and manifest["metadata"] == metadata,
      do: :ok,
      else: {:error, :reproduction_mismatch}
  end

  defp workspace(fun) do
    dir = Path.join(System.tmp_dir!(), "pudding-" <> Base.encode16(:crypto.strong_rand_bytes(16)))
    File.mkdir!(dir)

    try do
      File.chmod!(dir, 0o700)
      fun.(dir)
    after
      File.rm_rf!(dir)
    end
  end
end
