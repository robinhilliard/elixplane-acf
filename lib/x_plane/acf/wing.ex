defmodule XPlane.Acf.Wing do
  @moduledoc """
  A lifting surface (`_wing/<n>`): wings, stabilizers and other aero segments.

  X-Plane stores these in fixed, frequently sparse slots. Beyond the geometric
  scalars (`root_chord`, `tip_chord`, `dihedral`, ...) each wing references up
  to four airfoil files. `airfoil_files` is a map of the populated slots
  (`:root_1`, `:root_2`, `:tip_1`, `:tip_2`); `airfoils` is filled in by
  `XPlane.Acf.load_airfoils/2` with parsed `XPlane.Airfoil` structs.

  `crib` is the `_crib_x/y/z_arm` rib stations, indexed from 0. `le_offsets`
  is `_c_off_for_RIB`. `part` is the `_part` slot with the same index, when
  that slot exists.
  """

  use XPlane.Acf.Component,
    kind: :wing,
    prefix: "_wing",
    extra: [:airfoil_files, :airfoils, :crib, :le_offsets, :part]

  alias XPlane.Acf.{Array, Part}

  @airfoil_slots [
    root_1: "_afl_file_R0",
    root_2: "_afl_file_R1",
    tip_1: "_afl_file_T0",
    tip_2: "_afl_file_T1"
  ]

  defp augment(doc, index, base) do
    Map.merge(base, %{
      airfoil_files: airfoil_files(doc, index),
      airfoils: %{},
      crib: crib(doc, index),
      le_offsets: indexed_floats(doc, index, "_c_off_for_RIB"),
      part: part(doc, index)
    })
  end

  defp part(doc, index) do
    if Array.group(doc, "_part", index) == %{} do
      nil
    else
      Part.from_doc(doc, index)
    end
  end

  defp crib(doc, index) do
    case arm_indices(doc, index) do
      [] ->
        nil

      indices ->
        Enum.map(0..Enum.max(indices), fn i ->
          %{
            x: Array.get_float(doc, "_wing", index, "_crib_x_arm/#{i}"),
            y: Array.get_float(doc, "_wing", index, "_crib_y_arm/#{i}"),
            z: Array.get_float(doc, "_wing", index, "_crib_z_arm/#{i}")
          }
        end)
    end
  end

  defp arm_indices(doc, index) do
    group = Array.group(doc, "_wing", index)

    for axis <- ~w(x y z),
        {key, _} <- group,
        prefix = "_crib_#{axis}_arm/",
        String.starts_with?(key, prefix),
        {i, ""} <- [Integer.parse(String.replace_prefix(key, prefix, ""))],
        do: i
  end

  defp indexed_floats(doc, index, suffix) do
    group = Array.group(doc, "_wing", index)
    prefix = suffix <> "/"

    indices =
      for {key, _} <- group,
          String.starts_with?(key, prefix),
          {i, ""} <- [Integer.parse(String.replace_prefix(key, prefix, ""))],
          do: i

    case indices do
      [] ->
        nil

      _ ->
        Enum.map(0..Enum.max(indices), fn i ->
          Array.get_float(doc, "_wing", index, "#{suffix}/#{i}")
        end)
    end
  end

  defp airfoil_files(doc, index) do
    Enum.reduce(@airfoil_slots, %{}, fn {slot, suffix}, acc ->
      case Array.get(doc, "_wing", index, suffix) do
        nil -> acc
        "" -> acc
        file -> Map.put(acc, slot, file)
      end
    end)
  end
end
