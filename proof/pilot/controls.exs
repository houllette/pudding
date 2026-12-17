# Trusted pilot inputs only. Use a new output directory for every run.
Code.prepend_path(Path.expand("../../_build/dev/lib/pudding/ebin", __DIR__))

defmodule Pilot.Controls do
  @moduledoc false

  alias Pudding.Project.Manifest

  @root Path.expand("../..", __DIR__)
  @host Path.join(@root, "test/fixtures/projects/archive_path")
  @plan Path.join(__DIR__, "archive/plan.json")
  @baseline Path.join(__DIR__, "baseline.exs")
  @pins File.read!(Path.join(__DIR__, "pins.sha256"))
        |> String.split("\n", trim: true)
        |> Map.new(fn line ->
          [pin, name] = String.split(line, "  ")
          {Path.dirname(name), pin}
        end)
  @pin Map.fetch!(@pins, "archive")
  @budget_path Path.join(__DIR__, "budget/plan.json")
  @budget_pin Map.fetch!(@pins, "budget")
  @plug_path Path.join(__DIR__, "plug/plan.json")
  @plug_pin Map.fetch!(@pins, "plug")
  @run ["run", "--no-start", "--no-compile"]

  def run(trial, dir, independent) do
    File.mkdir!(dir)
    item = Path.join(trial, "archive")
    %{"review" => %{"id" => id}} = JSON.decode!(File.read!(Path.join(item, "review.log")))
    seal = baseline_id(File.read!(Path.join(item, "direct.log")))
    bundle = Path.join(item, "review")
    {:ok, manifest} = Pudding.load(bundle, id)

    files =
      Map.new(manifest["files"], fn {key, object} ->
        {key, File.read!(Path.join([bundle, "objects", object["sha256"]]))}
      end)

    results = [
      witness(dir, files),
      changed_plan(dir, "omitted", &List.delete_at(&1, 0)),
      changed_plan(
        dir,
        "narrower",
        &update_in(&1, [Access.at(0), "requires"], fn _ -> "valid_only" end)
      ),
      negative_law(dir, independent, "duplicate", @plan, @pin),
      negative_law(dir, independent, "circular", @budget_path, @budget_pin),
      mislabeled(
        dir,
        @host,
        "budget",
        @budget_path,
        @budget_pin,
        1,
        "Elixir.Pilot.Budget.binary/1"
      ),
      mislabeled(
        dir,
        @root,
        "plug",
        @plug_path,
        @plug_pin,
        0,
        "Elixir.Plug.HTML.html_escape_to_iodata/1"
      ),
      scope_change(trial, dir, independent),
      substituted(dir, manifest, files, seal),
      model(dir)
    ]

    host = project(dir)
    start = fresh(host, dir, "initial")
    original = Path.join(host, "lib/fixed.ex")
    fixed = File.read!(original)
    # Move the repeated literal set to one module attribute. Keep the same API and proof.
    refactored =
      fixed
      |> String.replace(~s|component in [<<>>, ".", ".."]|, "component in @forbidden")
      |> String.replace("  @doc ", ~s|  @forbidden [<<>>, ".", ".."]\n\n  @doc |, global: false)

    true = fixed != refactored
    File.write!(original, refactored)
    compile(host, "refactor", dir)
    stale(host, dir, "changed-target", start)
    negative_pair(host, dir, "proof-drift", "ArchivePathProof", "proof_incomplete")
    refactor_binding(dir)
    after_edit = fresh(host, dir, "refactored", start)
    true = after_edit.diff["policy"] == %{}
    true = "beam/Elixir.ArchivePath.Fixed.beam" in after_edit.diff["changed_files"]
    true = start.export != after_edit.export

    if independent do
      ok(
        host,
        dir,
        "refactor-replay",
        replay(after_edit.bundle, after_edit.id, after_edit.binding)
      )
    end

    # A dependency-only BEAM change on a disposable copy, with identical executable policy.
    reference = Path.join(dir, "project/lib/pudding/contracts/path_policy.ex")
    reference_bytes = File.read!(reference)

    File.write!(
      reference,
      String.replace(
        reference_bytes,
        "Executable byte policy",
        "Synthetic control copy of the byte policy"
      )
    )

    compile(host, "dependency", dir)
    stale(host, dir, "changed-dependency", after_edit)

    results =
      results ++
        [
          %{
            "control" => "target and dependency freshness",
            "direct" => "refused both",
            "pudding" => "refused both"
          },
          %{
            "control" => "module attribute refactor",
            "direct" => "failed then accepted after proof edit",
            "pudding" => "failed then accepted after proof edit",
            "proof_lines_added" => 9,
            "proof_lines_removed" => 10,
            "same_policy" => true,
            "same_export" => false,
            "independent_replay" => independent,
            "export_sha256" => after_edit.export,
            "plan_sha256" => elem(after_edit.binding, 1),
            "changed_files" => after_edit.diff["changed_files"]
          }
        ]

    # A real guard edit in the synthetic host. Every finite example still passes.
    File.write!(reference, reference_bytes)
    File.write!(original, fixed)
    laws = Path.join(host, "lib/laws.ex")
    old_laws = File.read!(laws)
    guard = "def binary_contract_requires(input), do: is_binary(input)"

    File.write!(
      laws,
      String.replace(old_laws, guard, guard <> ~s| and input != "marker"|, global: false)
    )

    compile(host, "guard", dir)
    negative_pair(host, dir, "predicate-change", "MatchError", "predicate_changed")
    File.write!(laws, old_laws)

    File.write!(
      original,
      String.replace(
        fixed,
        "  def validate(input)",
        ~s|  def validate(".."), do: {:ok, [".."]}\n  def validate(input)|
      )
    )

    compile(host, "violation", dir)
    negative_pair(host, dir, "wrong-result", "checks.exs", "checks.exs")

    all =
      results ++
        [
          %{
            "control" => "stronger guard with unchanged names",
            "direct" => "refused",
            "pudding" => "refused"
          },
          %{"control" => "synthetic wrong result", "direct" => "refused", "pudding" => "refused"}
        ]

    File.write!(Path.join(dir, "summary.json"), :json.format(all))
  end

  defp witness(dir, files) do
    beams = Path.join(dir, "witness")
    File.mkdir!(beams)
    for {"beam/" <> file, bytes} <- files, do: File.write!(Path.join(beams, file), bytes)
    {log, 0} = System.cmd("elixir", ["-pa", beams, Path.join(__DIR__, "witness.exs"), beams])
    File.write!(Path.join(dir, "witness.log"), log)
    %{"control" => "synthetic archive witness", "result" => "violation_reproduced"}
  end

  defp changed_plan(dir, key, change) do
    source = Path.join(dir, key <> ".json")
    data = JSON.decode!(File.read!(@plan))
    File.write!(source, JSON.encode!(Map.update!(data, "claims", change)))

    reject(
      @host,
      dir,
      key <> "-direct",
      @run ++ [@baseline, source, @pin, Path.join(dir, key)],
      "MatchError"
    )

    reject(
      @host,
      dir,
      key <> "-review",
      ["pudding.review", "--plan", source, "--pin", @pin, "--out", Path.join(dir, key)],
      "plan_pin_mismatch"
    )

    %{"control" => key <> " plan", "direct" => "refused", "pudding" => "refused"}
  end

  defp negative_law(dir, independent, key, plan, pin) do
    out = Path.join(dir, key)
    ok(@host, dir, key, @run ++ [Path.join(__DIR__, "negative.exs"), key, out, plan, pin])
    reject(@host, dir, key <> "-guard", guard(plan, pin, out), "generated laws changed")

    if independent do
      {log, 0} =
        System.cmd(
          "sh",
          [Path.join(@root, "priv/review/replay.sh"), Path.join(out, "proof.ndjson")],
          stderr_to_stdout: true
        )

      {:ok, _} = Pudding.Recheck.check(log, Manifest.file_digest!(Path.join(out, "proof.ndjson")))
      File.write!(Path.join(dir, key <> "-kernels.log"), log)
    end

    %{
      "control" => key <> " law",
      "lynx" => "accepted",
      "kernel_replay" => independent,
      "protected_definitions" => if(key == "duplicate", do: "mismatch", else: "match"),
      "type_check" => "refused",
      "extra_guard" => "refused",
      "export_sha256" => Manifest.file_digest!(Path.join(out, "proof.ndjson"))
    }
  end

  # A maintainer error in a new, explicitly pinned plan. The named function
  # exists but is not the subject of the postcondition. The laws are unchanged.
  defp mislabeled(dir, host, label, source, original, index, target) do
    key = "misnamed-" <> label
    base = Path.join(dir, key)
    File.cp_r!(Path.dirname(source), base)
    {:ok, plan, _} = Pudding.Plan.load(source, original)
    changed = put_in(plan, ["claims", Access.at(index), "target"], target)
    path = Path.join(base, "plan.json")
    File.write!(path, Manifest.canonical(changed))
    pin = Manifest.file_digest!(path)
    direct = Path.join(dir, key <> "-direct")
    ok(host, dir, key <> "-direct", @run ++ [@baseline, path, pin, direct])
    ok(host, dir, key <> "-guard", guard(path, pin, Path.join(direct, "generated")))

    reject(
      host,
      dir,
      key <> "-review",
      [
        "pudding.review",
        "--plan",
        path,
        "--pin",
        pin,
        "--out",
        Path.join(dir, key <> "-review")
      ],
      "postcondition does not reference the named target"
    )

    %{
      "control" => "misnamed target in newly pinned " <> label <> " plan",
      "direct" => "missed",
      "extra_guard" => "missed",
      "pudding" => "refused"
    }
  end

  # The same theorem can accompany a different review scope. The new pin is
  # intentional here. Surface the wording change even if the export is identical.
  defp scope_change(trial, dir, independent) do
    bundle = Path.join([trial, "plug", "review"])
    previous = Manifest.load!(bundle)
    base = Path.join(dir, "scope")
    File.cp_r!(Path.dirname(@plug_path), base)
    {:ok, plan, _} = Pudding.Plan.load(@plug_path, @plug_pin)
    changed = update_in(plan["exclusions"], &["Email clients" | &1])
    File.write!(Path.join(base, "plan.json"), Manifest.canonical(changed))
    current = fresh(@root, dir, "scope", %{bundle: bundle, id: previous["id"]})
    true = current.export == previous["metadata"]["export_sha256"]
    ["plan.json"] = current.diff["changed_files"]
    ["exclusions"] = Map.keys(current.diff["policy"])
    true = current.diff["policy"]["exclusions"]["to"] == changed["exclusions"]

    if independent do
      ok(@root, dir, "scope-replay", replay(current.bundle, current.id, current.binding))
    end

    %{
      "control" => "new Plug exclusion",
      "same_export" => true,
      "changed_files" => current.diff["changed_files"],
      "policy" => current.diff["policy"],
      "independent_replay" => independent
    }
  end

  defp guard(plan, pin, generated),
    do: @run ++ [Path.join(__DIR__, "guard.exs"), plan, pin, generated]

  defp substituted(dir, manifest, files, seal) do
    path = Path.join(dir, "duplicate")
    changed = Map.put(files, "proof.ndjson", File.read!(Path.join(path, "proof.ndjson")))
    replacement = Path.join(dir, "resealed")
    {:ok, forged} = Manifest.seal(replacement, manifest["metadata"], changed)

    reject(
      @host,
      dir,
      "stale-direct",
      @run ++ [@baseline, @plan, @pin, path, seal],
      "baseline evidence changed"
    )

    reject(@host, dir, "stale-review", replay(replacement, manifest["id"]), "bundle_pin_mismatch")
    # Even when presented with a new bundle ID, reproduction must detect substitution.
    reject(@host, dir, "new-id", replay(replacement, forged["id"]), "reproduction_mismatch")

    %{
      "control" => "substituted valid export",
      "direct" => "refused",
      "pudding" => "refused",
      "new_bundle_id" => "refused"
    }
  end

  defp model(dir) do
    env = [{"MIX_DEPS_PATH", Path.join(@root, "deps")}]
    ok(@host, dir, "model-direct", baseline(dir, "model"), env)
    reject(@host, dir, "model-review", review(dir, "model"), "lynx_build_path_mismatch", env)
    check = guard(@plan, @pin, Path.join([dir, "model-direct", "generated"]))
    ok(@host, dir, "source-match", check)
    reject(@host, dir, "source-mismatch", check, "different Lynx checkout", env)

    %{
      "control" => "same-version backend from another checkout",
      "direct" => "missed",
      "direct_with_source_check" => "refused",
      "pudding" => "refused"
    }
  end

  defp project(dir) do
    root = Path.join(dir, "project")
    host = Path.join(root, "test/fixtures/projects/archive_path")
    File.mkdir_p!(host)
    File.mkdir_p!(Path.join(root, "priv"))

    for file <- ~w(mix.exs mix.lock lib priv/review),
        do: File.cp_r!(Path.join(@root, file), Path.join(root, file))

    for file <- ~w(mix.exs mix.lock lib),
        do: File.cp_r!(Path.join(@host, file), Path.join(host, file))

    compile(host, "initial", dir)
    host
  end

  defp compile(host, key, dir),
    do: ok(host, dir, "compile-" <> key, ["compile", "--warnings-as-errors"])

  # Change only the proof and its pin. Never edit the frozen archive evidence
  # or the generated translations. The replacement is a pilot candidate.
  defp refactor_binding(dir) do
    {:ok, plan, files} = Pudding.Plan.load(@plan, @pin)
    base = Path.join(dir, "binding")
    proof = "postlude/ArchivePathProof.lean"
    dest = Path.join(base, proof)
    patch = Path.join(__DIR__, "archive/refactor.patch")
    File.mkdir_p!(Path.dirname(dest))
    File.write!(dest, files[proof])

    {_, 0} =
      System.cmd("git", ["apply", "--no-index", patch],
        cd: Path.dirname(dest),
        env: [{"GIT_CEILING_DIRECTORIES", base}]
      )

    hash = Manifest.file_digest!(dest)
    true = hash == "a71310d9461afa35a5a982b17325c815a7a5111482cb7c1051987a51cb8a2835"

    inputs =
      for {name, spec} <- plan["inputs"], into: %{} do
        if name != proof, do: File.write!(Path.join(base, name), files[name])
        {name, Map.put(spec, "path", name)}
      end

    plan = Map.put(plan, "inputs", put_in(inputs, [proof, "sha256"], hash))
    File.write!(Path.join(base, "plan.json"), Manifest.canonical(plan))
  end

  defp binding_for(dir, "refactored") do
    path = Path.join([dir, "binding", "plan.json"])
    {path, Manifest.file_digest!(path)}
  end

  defp binding_for(dir, "scope") do
    path = Path.join([dir, "scope", "plan.json"])
    {path, Manifest.file_digest!(path)}
  end

  defp binding_for(_dir, _key), do: {@plan, @pin}

  defp baseline(dir, key) do
    {plan, pin} = binding_for(dir, key)
    @run ++ [@baseline, plan, pin, Path.join(dir, key <> "-direct")]
  end

  defp review(dir, key) do
    {plan, pin} = binding_for(dir, key)

    [
      "pudding.review",
      "--plan",
      plan,
      "--pin",
      pin,
      "--out",
      Path.join(dir, key <> "-review"),
      "--json"
    ]
  end

  defp replay(bundle, id, {plan, pin} \\ {@plan, @pin}),
    do: ["pudding.replay", "--plan", plan, "--pin", pin, "--bundle", bundle, "--id", id]

  defp fresh(host, dir, key, previous \\ nil) do
    base = ok(host, dir, key <> "-direct", baseline(dir, key))
    diff = if previous, do: ["--against", previous.bundle, "--previous-id", previous.id], else: []
    raw = ok(host, dir, key <> "-review", review(dir, key) ++ diff)
    %{"review" => manifest, "changes" => changes} = JSON.decode!(raw)
    direct = Path.join(dir, key <> "-direct")
    {plan, pin} = binding_for(dir, key)
    ok(host, dir, key <> "-guard", guard(plan, pin, Path.join(direct, "generated")))
    digest = Manifest.file_digest!(Path.join(direct, "proof.ndjson"))
    ^digest = manifest["metadata"]["export_sha256"]

    %{
      bundle: Path.join(dir, key <> "-review"),
      binding: binding_for(dir, key),
      id: manifest["id"],
      export: digest,
      direct: direct,
      seal: baseline_id(base),
      diff: changes
    }
  end

  defp baseline_id(log) do
    [_, seal] = Regex.run(~r/Baseline ID ([a-f0-9]{64})/, log)
    seal
  end

  defp stale(host, dir, key, previous) do
    {plan, pin} = previous.binding

    reject(
      host,
      dir,
      key <> "-direct",
      @run ++ [@baseline, plan, pin, previous.direct, previous.seal],
      "baseline evidence changed"
    )

    reject(
      host,
      dir,
      key <> "-review",
      replay(previous.bundle, previous.id, previous.binding),
      "stale_input"
    )
  end

  defp negative_pair(host, dir, key, direct_error, review_error) do
    reject(host, dir, key <> "-direct", baseline(dir, key), direct_error)
    reject(host, dir, key <> "-review", review(dir, key), review_error)
  end

  defp ok(host, dir, key, args, env \\ []) do
    {log, 0} = exec(host, dir, key, args, env)
    log
  end

  defp reject(host, dir, key, args, expected, env \\ []) do
    {log, status} = exec(host, dir, key, args, env)

    if status == 0 or not String.contains?(log, expected),
      do: raise("Unexpected result in #{key}. See #{dir}")
  end

  defp exec(host, dir, key, args, env) do
    env =
      cond do
        host == @root -> [{"MIX_ENV", "dev"} | env]
        env == [] -> [{"MIX_ENV", "prod"}, {"MIX_DEPS_PATH", Path.join(@host, "deps")}]
        true -> [{"MIX_ENV", "prod"} | env]
      end

    {log, status} =
      System.cmd("mix", args,
        cd: host,
        env: [{"HEX_OFFLINE", "1"} | env],
        stderr_to_stdout: true
      )

    File.write!(Path.join(dir, key <> ".log"), log, [:exclusive])
    IO.puts("#{key} (exit #{status})")
    {log, status}
  end
end

[trial, dir | flags] = System.argv()
true = flags in [[], ["--independent"]]
Pilot.Controls.run(Path.expand(trial), Path.expand(dir), flags != [])
