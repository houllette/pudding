alias Pilot.FieldValue

for value <- [<<>>, "ab", "a\tb", <<128, 255>>] do
  true = FieldValue.expected(value)
  true = FieldValue.exact(value)
end

for b <- 0..255, c <- 0..255 do
  true = FieldValue.binary(<<b, c>>)
  true = FieldValue.exact(<<b, c>>)
end

for b <- 0..255 do
  true = FieldValue.exact(<<b>>)
  true = FieldValue.exact(<<65, b, 90>>)
end

%{"examples" => 4, "byte_pairs" => 65_536, "single_and_interior_bytes" => 512}
