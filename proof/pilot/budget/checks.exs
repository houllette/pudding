alias Pilot.Budget
sizes = Enum.to_list(0..70) ++ [128, 256, 512, 1024]

for n <- sizes do
  input = :binary.copy("1", n)
  true = Budget.binary(input)
  true = Budget.accounted(input)
  true = Budget.preview_exact(input)
end

%{"input_sizes" => length(sizes)}
