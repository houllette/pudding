Code.require_file("../../proof/pilot/advisories/sample.exs", __DIR__)

defmodule Pudding.AdvisoriesTest do
  use ExUnit.Case, async: true
  alias Pudding.Project.Manifest

  @dir Path.expand("../../proof/pilot/advisories", __DIR__)

  test "the dated study reports the entire selected set including the open costs" do
    sample = File.read!(Path.join(@dir, "2026-12-17.json")) |> JSON.decode!()
    guide = File.read!(Path.join(@dir, "README.md"))
    rows = sample["selected"]
    ids = Enum.map(rows, & &1["cve"])
    assert length(rows) == 10
    assert length(Enum.uniq(ids)) == 10

    assert Enum.map(rows, & &1["published"]) ==
             Enum.sort(Enum.map(rows, & &1["published"]), :desc)

    assert Enum.frequencies_by(rows, &hd(&1["packages"])) == %{"absinthe" => 9, "oban_web" => 1}
    assert Enum.count(rows, &(&1["weaknesses"] == ["CWE-407"])) == 8
    assert hd(ids) == "CVE-2026-141134"
    assert List.last(ids) == "CVE-2026-146897"
    assert Enum.all?(ids, &(guide =~ "https://cna.erlef.org/cves/#{&1}.html"))
  end

  test "the selector hashes the supplied bytes and takes only ten distinct CVEs" do
    records =
      for n <- 1..12 do
        date = Date.add(~D[2026-12-01], n - 1)

        row = %{
          "id" => "CVE-2026-#{1000 + n}",
          "published" => "#{date}T00:00:00Z",
          "affected" => [%{"package" => %{"ecosystem" => "Hex", "name" => "example"}}]
        }

        {~c"#{n}.json", JSON.encode!(row)}
      end

    {:ok, {_, archive}} = :zip.create(~c"test.zip", records, [:memory])
    data = Pilot.Sample.from_zip(archive)
    assert data["records"] == 12
    assert data["eligible_cves"] == 12
    assert data["archive_sha256"] == Manifest.digest(archive)

    assert Enum.map(data["selected"], & &1["cve"]) ==
             for(n <- 1012..1003//-1, do: "CVE-2026-#{n}")
  end

  test "selects original publication rather than edits or duplicate advisories" do
    base = %{
      "id" => "first",
      "aliases" => ["CVE-2026-1234"],
      "published" => "2026-12-01T04:00:00Z",
      "modified" => "2026-12-11T04:00:00Z",
      "affected" => [%{"package" => %{"ecosystem" => "Hex", "name" => "example"}}]
    }

    duplicate = %{base | "id" => "mirror", "published" => "2026-12-06T04:00:00Z"}

    newer = %{
      base
      | "id" => "newer",
        "aliases" => ["CVE-2026-9876"],
        "published" => "2026-12-01T03:30:00-01:00"
    }

    invalid = %{base | "aliases" => ["CVE-2026-9999"]}

    rows =
      Pilot.Sample.select([
        duplicate,
        base,
        newer,
        Map.put(invalid, "withdrawn", "2026-12-08T04:00:00Z"),
        put_in(invalid, ["affected"], [%{"package" => %{"ecosystem" => "npm", "name" => "other"}}]),
        %{invalid | "aliases" => []}
      ])

    assert Enum.map(rows, & &1["id"]) == ["newer", "first"]
  end
end
