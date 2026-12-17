Code.require_file("sample.exs", __DIR__)
[path] = System.argv()
snapshot = Pilot.Sample.from_zip(File.read!(path))
IO.write(:json.format(snapshot))
