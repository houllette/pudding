alias Absinthe.Utils
alias Pilot.Prefix

# Independent finite oracle by prefix length, including odd and all-underscore inputs.
suffixes = [<<>> | for(byte <- 0..255, byte != ?_, do: <<byte, ?_, 255>>)]

for n <- 0..33, tail <- suffixes do
  pairs = :binary.copy("__", div(n, 2))
  leftover = :binary.copy("_", rem(n, 2)) <> tail
  input = :binary.copy("_", n) <> tail
  {^pairs, ^leftover} = Utils.split_double_underscores(input)
  true = Prefix.exact(input)
  true = Prefix.progress(input)
  true = Prefix.converted(input)
end

alphabet = Enum.to_list(?a..?z) ++ Enum.to_list(?A..?Z) ++ [?_, ?1]
names = for a <- alphabet, b <- alphabet, do: <<a, b>>
examples = ["", "fieldName", "__myField", "___HTTPCode", "abc123XYZ", "some.value", "a.b.C"]

for name <- examples ++ names do
  expected = Macro.underscore(name)
  ^expected = Absinthe.Adapter.LanguageConventions.to_internal_name(name, :field)
end

%{
  "prefix_and_suffix_pairs" => 34 * length(suffixes),
  "ordinary_names" => length(examples ++ names)
}
