defmodule XPlane.Acf.Validate do
  @moduledoc """
  Structural checks for an `.acf` document.

  `XPlane.Acf.read/1` and `XPlane.Acf.parse/1` run `validate/1` and return
  `{:error, [Issue.t()]}` instead of a document when any check fails. The
  file is not rewritten.

  The rules are X-Plane format invariants:

    * On a wing slot that has `_els`, `1 <= _els <= 10`, and `_els` is no
      larger than each present element array (`_flap1`, `_ailn1`, `_elev1`,
      `_inc_elev1`, `_rudd1`, `_incidence`, and any `*crat*` array).
    * On a part slot that has `_s_dim` and `_geo_xyz`, `_s_dim` is an integer
      `>= 1` and stations `0 .. _s_dim - 1` each have point 0. Stations
      written past `_s_dim` are padding and are allowed.

  A slot with no `_els`, or an `_els` with no element arrays, is left alone.
  A part with `_s_dim` but no `_geo_xyz` is left alone apart from `_s_dim >= 1`.
  """

  alias XPlane.Acf.{Array, Document, Value}

  defmodule Issue do
    @moduledoc """
    One structural problem in an `.acf` document.

    `code` is `:element_count`, `:element_array_short`, `:station_count`, or
    `:station_missing`. `slot` is the `_wing` or `_part` index.
    """

    defstruct [:code, :slot, :els, :array, :count, :station, :message]

    @type code :: :element_count | :element_array_short | :station_count | :station_missing
    @type t :: %__MODULE__{
            code: code(),
            slot: non_neg_integer(),
            els: integer() | nil,
            array: String.t() | nil,
            count: integer() | nil,
            station: non_neg_integer() | nil,
            message: String.t()
          }
  end

  @element_arrays ~w(_flap1 _ailn1 _elev1 _inc_elev1 _rudd1 _incidence)
  @max_elements 10

  @doc """
  Run every structural check.

  Returns `{:ok, doc}` or `{:error, issues}` with one issue per failed rule.
  """
  @spec validate(Document.t()) :: {:ok, Document.t()} | {:error, [Issue.t()]}
  def validate(%Document{} = doc) do
    finish(doc, wing_issues(doc) ++ part_issues(doc))
  end

  @doc """
  Check `_els` against the element arrays on each wing slot.

  Same return shape as `validate/1`.
  """
  @spec wing_elements(Document.t()) :: {:ok, Document.t()} | {:error, [Issue.t()]}
  def wing_elements(%Document{} = doc), do: finish(doc, wing_issues(doc))

  @doc """
  Check `_s_dim` against the `_geo_xyz` stations on each part slot.

  Same return shape as `validate/1`.
  """
  @spec part_stations(Document.t()) :: {:ok, Document.t()} | {:error, [Issue.t()]}
  def part_stations(%Document{} = doc), do: finish(doc, part_issues(doc))

  defp finish(doc, []), do: {:ok, doc}
  defp finish(_doc, issues), do: {:error, issues}

  defp wing_issues(doc) do
    doc
    |> Array.indices("_wing")
    |> Enum.flat_map(&wing_slot_issues(doc, &1))
  end

  defp wing_slot_issues(doc, index) do
    case Array.get_integer(doc, "_wing", index, "_els") do
      nil ->
        []

      els ->
        range_issues(index, els) ++ array_issues(doc, index, els)
    end
  end

  defp range_issues(_index, els) when els >= 1 and els <= @max_elements, do: []

  defp range_issues(index, els) do
    [
      %Issue{
        code: :element_count,
        slot: index,
        els: els,
        message:
          "Wing #{index} has _els #{els}, outside 1..#{@max_elements}. " <>
            "Plane Maker treats _els as how many control-array entries to read on open, " <>
            "and those arrays are stored at most #{@max_elements} long. " <>
            "A count outside that range makes the cold-load wing mesh read past the arrays " <>
            "and draw a corrupted panel until a wing tab rebuilds it."
      }
    ]
  end

  defp array_issues(doc, index, els) do
    group = Array.group(doc, "_wing", index)

    group
    |> element_array_names()
    |> Enum.flat_map(fn name ->
      case declared_count(group, name) do
        count when is_integer(count) and els > count ->
          [
            %Issue{
              code: :element_array_short,
              slot: index,
              els: els,
              array: name,
              count: count,
              message:
                "Wing #{index} has _els #{els}, but #{name} only has #{count} entries. " <>
                  "Plane Maker's cold-load mesh walks _els entries of #{name}. " <>
                  "Past the stored array it reads whatever follows in the file, " <>
                  "so the panel is drawn wrong (rotated or too long) until a wing tab rebuilds it from the airfoils."
            }
          ]

        _ ->
          []
      end
    end)
  end

  defp element_array_names(group) do
    crat =
      group
      |> Map.keys()
      |> Enum.flat_map(fn key ->
        case String.split(key, "/", parts: 2) do
          [name, _] ->
            if String.contains?(name, "crat"), do: [name], else: []

          _ ->
            []
        end
      end)

    (@element_arrays ++ crat)
    |> Enum.uniq()
    |> Enum.filter(&(declared_count(group, &1) != nil))
  end

  defp declared_count(group, name) do
    case Map.fetch(group, "#{name}/count") do
      {:ok, raw} ->
        Value.to_integer(raw)

      :error ->
        case index_keys(group, name) do
          [] -> nil
          indices -> Enum.max(indices) + 1
        end
    end
  end

  defp index_keys(group, name) do
    prefix = name <> "/"

    for {key, _} <- group,
        String.starts_with?(key, prefix),
        rest = String.replace_prefix(key, prefix, ""),
        {i, ""} <- [Integer.parse(rest)],
        do: i
  end

  defp part_issues(doc) do
    doc
    |> Array.indices("_part")
    |> Enum.flat_map(&part_slot_issues(doc, &1))
  end

  defp part_slot_issues(doc, index) do
    case Array.get(doc, "_part", index, "_s_dim") do
      nil ->
        []

      raw ->
        s_dim = Value.to_integer(raw)

        if s_dim < 1 do
          [
            %Issue{
              code: :station_count,
              slot: index,
              count: s_dim,
              message:
                "Part #{index} has _s_dim #{raw}. " <>
                  "_s_dim is how many mesh stations Plane Maker draws for that part on a cold load, so it has to be at least 1."
            }
          ]
        else
          geo_issues(doc, index, s_dim)
        end
    end
  end

  defp geo_issues(doc, index, s_dim) do
    group = Array.group(doc, "_part", index)

    complete =
      group
      |> Map.keys()
      |> Enum.flat_map(&station_index/1)
      |> Enum.uniq()
      |> Enum.filter(&point0_complete?(group, &1))
      |> Enum.sort()

    cond do
      complete == [] ->
        []

      s_dim - 1 > Enum.max(complete) ->
        [
          %Issue{
            code: :station_count,
            slot: index,
            count: s_dim,
            station: Enum.max(complete),
            message:
              "Part #{index} has _s_dim #{s_dim}, but the last complete _geo_xyz station is #{Enum.max(complete)}. " <>
                "Plane Maker draws stations 0 through _s_dim - 1 when the file is opened. " <>
                "Stations that were never written are read as garbage, so the part mesh is wrong until it is rebuilt."
          }
        ]

      true ->
        Enum.flat_map(0..(s_dim - 1), fn si ->
          if si in complete do
            []
          else
            [
              %Issue{
                code: :station_missing,
                slot: index,
                count: s_dim,
                station: si,
                message:
                  "Part #{index} station #{si} has no _geo_xyz point 0, and _s_dim is #{s_dim}, so Plane Maker will read that station on a cold load. " <>
                    "A hole in the active stations makes the mesh skip or jump."
              }
            ]
          end
        end)
    end
  end

  defp station_index("_geo_xyz/" <> rest) do
    case String.split(rest, ",") do
      [si, _pi, _axis] ->
        case Integer.parse(si) do
          {i, ""} -> [i]
          _ -> []
        end

      _ ->
        []
    end
  end

  defp station_index(_), do: []

  defp point0_complete?(group, si) do
    Enum.all?(0..2, &Map.has_key?(group, "_geo_xyz/#{si},0,#{&1}"))
  end
end
