alias Pilot.Escape

special = ["<", ">", "&", "\"", "'", "plain", "", "αβ", <<0, 255>>]
bytes = for b <- 0..255, do: <<b>>

cases =
  ["" | bytes] ++
    for(b <- 0..255, c <- 0..255, do: <<b, c>>) ++
    ["αβ<&", "a<&b'>", "x" <> :binary.copy("&", 200)]

for input <- cases do
  true = Escape.binary(input)
  true = Escape.string_exact(input)
  true = Escape.iodata_exact(input)
end

# Each segment originates outside the template. Only the two fixed tags are markup.
for left <- special, selected <- special, right <- special do
  true = Escape.segments(left, selected, right)
  true = Escape.highlight_exact(left, selected, right)
end

"&lt;<mark>&amp;</mark>&gt;" = Escape.highlight("<", "&", ">")
%{"binary_pairs_and_examples" => length(cases), "highlight_triples" => length(special) ** 3}
