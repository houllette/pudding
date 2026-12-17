# Valid proofs of the wrong obligations. No claim of a Lynx defect.
# Run in the trusted host with the same time and resource limits.
[example, dir, plan_path, pin] = System.argv()
{:ok, plan, files} = Pudding.Plan.load(plan_path, pin)
{:ok, _} = Application.ensure_all_started(:lynx)
File.mkdir!(dir)

{module, laws, options} =
  case example do
    "duplicate" ->
      [binary, wrapper] = ArchivePath.Laws.laws()
      src = files["postlude/ArchivePathProof.lean"]
      [_, tail] = String.split(src, "theorem nonbinary_wrapper (input : Term)", parts: 2)
      [_, body] = String.split(tail, " := by\n", parts: 2)
      [proof, _] = String.split(body, "\nend ArchivePathProof", parts: 2)
      proof = String.replace(proof, ~r/^  /m, "")

      # Only the wrapper is reachable. Use its original proof directly.
      requests =
        for name <- [binary.name, wrapper.name], do: %{wrapper | name: name, proof: proof}

      {ArchivePath.Laws, requests, []}

    "circular" ->
      [{Pilot.Budget, beam}] =
        Code.compile_string(files["predicates.ex"], "/pudding/inputs/predicates.ex")

      # Keep all predicate definitions and proof sources. Simulate a binding
      # bug where the second law assumes the very result it should establish.
      requests = [
        %{
          name: {:accounted, [Lynx.var(:input)]},
          requires: :binary,
          ensures: :accounted,
          trust: :kernel,
          proof: "exact BudgetProof.accounted input requires"
        },
        %{
          name: {:preview_exact, [Lynx.var(:input)]},
          requires: :preview_exact,
          ensures: :preview_exact,
          trust: :kernel,
          proof: "exact requires"
        }
      ]

      {beam, requests, [postlude: [Path.expand("budget/postlude", __DIR__)]]}
  end

export = Path.join(dir, "proof.ndjson")

reports =
  Lynx.verify(
    module,
    laws,
    options ++
      [
        cache: false,
        export: export,
        debug: :olean,
        debug_dir: dir,
        options: [maxRecDepth: 4096, maxHeartbeats: 2_000_000]
      ]
  )

true =
  reports != [] and
    Enum.all?(reports, &(&1.status == :ok and &1.diagnostics == [] and not &1.cached))

names = Enum.map(plan["claims"], &Pudding.Plan.name/1)
^names = for r <- reports, t <- r.theorems, do: t.name

for {name, hash} <- plan["definitions"], name == plan["module"] do
  file = Path.join(dir, String.replace(name, ".", "/") <> ".lean")
  matches = Pudding.Project.Manifest.file_digest!(file) == hash
  true = matches == (example == "circular")
end

IO.puts("Both names and both proofs checked. Expected predicate inventory confirmed.")
File.write!(Path.join(dir, "Claims.lean"), Pudding.Verification.types(plan))
{:ok, root} = Pudding.Project.Capture.lynx_root()
libraries = Path.join(root, "Lean/.lake/build/lib/lean")

{log, 1} =
  System.cmd("lean", ["Claims.lean"],
    cd: dir,
    env: [{"LEAN_PATH", dir <> ":" <> libraries}],
    stderr_to_stdout: true
  )

File.write!(Path.join(dir, "mismatch.log"), log)
reason = if example == "circular", do: "statement mismatch", else: "binary_contract_requires/1"
true = String.contains?(log, reason)
IO.puts("Independent type check rejected the missing obligation")
