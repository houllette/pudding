defmodule Pilot.Sample do
  @moduledoc """
  Select the ten newest distinct CVEs affecting Hex in an OSV bulk archive.
  No network, project execution, version matching or automatic policy changes.
  """

  @spec from_zip(bytes :: binary()) :: map()
  def from_zip(bytes) do
    {:ok, entries} = :zip.extract(bytes, [:memory])

    records =
      for {name, raw} <- entries, Path.extname(to_string(name)) == ".json", do: JSON.decode!(raw)

    rows = select(records)

    %{
      "source" => "https://storage.googleapis.com/osv-vulnerabilities/Hex/all.zip",
      "archive_sha256" => :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower),
      "records" => length(records),
      "eligible_cves" => length(rows),
      "selected" => Enum.take(rows, 10)
    }
  end

  @spec select(records :: [map()]) :: [map()]
  def select(records) do
    records
    |> Enum.reject(& &1["withdrawn"])
    |> Enum.flat_map(&expand/1)
    |> Enum.group_by(& &1["cve"])
    |> Enum.map(fn {_id, aliases} -> Enum.min_by(aliases, &order/1) end)
    |> Enum.sort_by(&order/1, :desc)
  end

  defp order(row) do
    {:ok, time, _} = DateTime.from_iso8601(row["published"])
    {DateTime.to_unix(time, :microsecond), row["id"], row["cve"]}
  end

  defp expand(row) do
    packages =
      for %{"package" => %{"ecosystem" => "Hex", "name" => name}} <- row["affected"], do: name

    ids = [row["id"] | row["aliases"] || []]

    for id <- ids, packages != [], Regex.match?(~r/^CVE-\d{4}-\d{4,}$/, id) do
      %{
        "id" => row["id"],
        "cve" => id,
        "packages" => packages |> Enum.uniq() |> Enum.sort(),
        "published" => Map.fetch!(row, "published"),
        "weaknesses" => Enum.sort(get_in(row, ["database_specific", "cwe_ids"]) || [])
      }
    end
  end
end
