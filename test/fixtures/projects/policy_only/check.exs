true = Mix.env() == :prod
false = Code.ensure_loaded?(Lynx)
false = Enum.any?(Application.started_applications(), &match?({:lynx, _, _}, &1))
{:ok, ["a", "b"]} = Pudding.Contracts.PathPolicy.expected("a/b")
false = Pudding.Result.proved?(%{outcome: :proved})
IO.puts("Production policy consumer works without Lynx")
