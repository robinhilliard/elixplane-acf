defmodule XPlane.Acf.Part do
  @moduledoc """
  A body or wing mesh slot (`_part/<n>`).

  `origin` is `_part_x/y/z`. `station_count` is `_s_dim`, the number of active
  stations. `ring_count` is `_r_dim`, the number of points in each station
  ring. `stations/2` reads `_geo_xyz/<station>,<point>,<axis>` for the active
  stations only.

  Points 14–17 of a wing station are span-parameter knots, not airfoil
  outline. They stay in the ring.
  """

  use XPlane.Acf.Component, kind: :part, prefix: "_part", extra: [:origin]

  alias XPlane.Acf.{Array, Document}

  @type point :: %{x: float() | nil, y: float() | nil, z: float() | nil}

  @doc """
  Active `_geo_xyz` stations for `index`, each a list of `%{x, y, z}` points.

  Returns `[]` when `_s_dim` is missing or below 1. When `_r_dim` is missing,
  a station's ring runs until a point with no components.
  """
  @spec stations(Document.t(), non_neg_integer()) :: [[point()]]
  def stations(%Document{} = doc, index) when is_integer(index) and index >= 0 do
    s_dim = Array.get_integer(doc, "_part", index, "_s_dim") || 0
    r_dim = Array.get_integer(doc, "_part", index, "_r_dim")

    if s_dim < 1 do
      []
    else
      Enum.map(0..(s_dim - 1), &ring(doc, index, &1, r_dim))
    end
  end

  defp augment(_doc, _index, base) do
    origin =
      if is_nil(base.origin_x) and is_nil(base.origin_y) and is_nil(base.origin_z) do
        nil
      else
        %{x: base.origin_x, y: base.origin_y, z: base.origin_z}
      end

    Map.put(base, :origin, origin)
  end

  defp ring(doc, index, si, r_dim) when is_integer(r_dim) and r_dim > 0 do
    Enum.map(0..(r_dim - 1), &point(doc, index, si, &1))
  end

  defp ring(doc, index, si, _r_dim) do
    Enum.reduce_while(0..10_000, [], fn pi, acc ->
      p = point(doc, index, si, pi)

      if is_nil(p.x) and is_nil(p.y) and is_nil(p.z) do
        {:halt, Enum.reverse(acc)}
      else
        {:cont, [p | acc]}
      end
    end)
  end

  defp point(doc, index, si, pi) do
    %{
      x: Array.get_float(doc, "_part", index, "_geo_xyz/#{si},#{pi},0"),
      y: Array.get_float(doc, "_part", index, "_geo_xyz/#{si},#{pi},1"),
      z: Array.get_float(doc, "_part", index, "_geo_xyz/#{si},#{pi},2")
    }
  end
end
