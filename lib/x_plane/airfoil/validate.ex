defmodule XPlane.Airfoil.Validate do
  @moduledoc """
  Structural checks and parameter-line warnings for `.afl` airfoils.

  `XPlane.Airfoil.read/1` and `XPlane.Airfoil.parse/1` run `structure/1`.
  A version 1110 file whose header or polar tables break the Laminar grid
  comes back as `{:error, [Issue.t()]}`. Versions 700 and 900 have no such
  grid and pass `structure/1`.

  `warnings/1` does not fail a load. It reports a parameter slot that
  disagrees with the tabulated curve, and endpoints that are not periodic.
  Real airfoils fail the periodicity check often enough that it is not an
  error. A parameter mismatch is the condition under which Airfoil Maker
  rewrites the ±20° rows on open.
  """

  alias XPlane.Airfoil
  alias XPlane.Airfoil.Polar

  defmodule Issue do
    @moduledoc """
    One airfoil finding.

    `severity` is `:error` for a structural failure and `:warning` for a
    parameter-line or periodicity finding. `polar` is the table index.
    `slot` is the parameter-line index when the finding is about one slot.
    """

    defstruct [:code, :severity, :polar, :slot, :message]

    @type t :: %__MODULE__{
            code: atom(),
            severity: :error | :warning,
            polar: non_neg_integer() | nil,
            slot: non_neg_integer() | nil,
            message: String.t()
          }
  end

  @device_line "1234 device type code"
  @shape_points 14
  @param_count 25
  @row_count 721
  @param_tolerance 0.02
  @slope_band 6
  @inner_band 20

  @doc """
  Alpha column of a canonical v1110 polar: 1° from -180 to -21, 0.1° from
  -20.0 to 20.0, and 1° from 21 to 180. 721 values.
  """
  @spec canonical_alphas() :: [float()]
  def canonical_alphas do
    Enum.concat([
      Enum.map(-180..-21, &(&1 * 1.0)),
      Enum.map(-200..200, &(&1 / 10)),
      Enum.map(21..180, &(&1 * 1.0))
    ])
  end

  @doc """
  Structural checks. Non-1110 airfoils return `{:ok, airfoil}`.
  """
  @spec structure(Airfoil.t()) :: {:ok, Airfoil.t()} | {:error, [Issue.t()]}
  def structure(%Airfoil{version: version} = airfoil) when version != 1110, do: {:ok, airfoil}

  def structure(%Airfoil{} = airfoil) do
    issues = header_issues(airfoil) ++ polar_issues(airfoil)
    if issues == [], do: {:ok, airfoil}, else: {:error, issues}
  end

  @doc """
  Parameter-line and periodicity warnings for a v1110 airfoil.

  Slot 1 (`dCl/dα` per degree) is a least-squares fit of `Cl` over ±6°.
  Slots 2, 3, 4, 7, 11, 21, and 24 are read off the ±20° band. Slots 22 and
  23 are `Cm` at the alphas stored in slots 19 and 20. A slot is reported
  when it disagrees with that derived value by more than 0.02.
  """
  @spec warnings(Airfoil.t()) :: [Issue.t()]
  def warnings(%Airfoil{version: version}) when version != 1110, do: []

  def warnings(%Airfoil{polars: polars}) do
    polars
    |> Enum.with_index()
    |> Enum.flat_map(fn {polar, index} ->
      periodicity_warning(polar, index) ++ parameter_warnings(polar, index)
    end)
  end

  defp header_issues(airfoil) do
    byte_issues(airfoil) ++ device_issues(airfoil) ++ shape_issues(airfoil)
  end

  defp byte_issues(%Airfoil{byte_order: order}) do
    if String.trim(order || "") == "I" do
      []
    else
      [error(:byte_order, nil, nil, "byte-order line must be I")]
    end
  end

  defp device_issues(%Airfoil{device_line: line}) do
    if String.trim(line || "") == @device_line do
      []
    else
      [error(:device_line, nil, nil, "device line must be #{@device_line}")]
    end
  end

  defp shape_issues(%Airfoil{shape_points: points})
       when is_list(points) and length(points) == @shape_points,
       do: []

  defp shape_issues(%Airfoil{shape_points: points}) do
    n = if is_list(points), do: length(points), else: 0

    [
      error(
        :shape_points,
        nil,
        nil,
        "v1110 airfoil must have #{@shape_points} shape points, got #{n}"
      )
    ]
  end

  defp polar_issues(%Airfoil{polars: polars}) do
    polars
    |> Enum.with_index()
    |> Enum.flat_map(fn {polar, index} -> polar_structure(polar, index) end)
  end

  defp polar_structure(%Polar{params: params, points: points}, index) do
    param_issue(params, index) ++ row_issues(points, index)
  end

  defp param_issue(params, _index) when length(params) == @param_count, do: []

  defp param_issue(params, index) do
    [
      error(
        :parameter_count,
        index,
        nil,
        "polar #{index} parameter line must have #{@param_count} floats, got #{length(params)}"
      )
    ]
  end

  defp row_issues(points, index) do
    cond do
      length(points) != @row_count ->
        [
          error(
            :row_count,
            index,
            nil,
            "polar #{index} must have #{@row_count} rows, got #{length(points)}"
          )
        ]

      true ->
        alpha_issues(points, index)
    end
  end

  defp alpha_issues(points, index) do
    expected = canonical_alphas()

    mismatch =
      points
      |> Enum.zip(expected)
      |> Enum.with_index()
      |> Enum.find(fn {{{alpha, _, _, _}, want}, _i} -> abs(alpha - want) > 1.0e-4 end)

    case mismatch do
      nil ->
        []

      {{{alpha, _, _, _}, want}, i} ->
        [
          error(
            :alpha_grid,
            index,
            nil,
            "polar #{index} alpha[#{i}] must be #{want}, got #{alpha}"
          )
        ]
    end
  end

  defp periodicity_warning(%Polar{points: []}, _index), do: []

  defp periodicity_warning(%Polar{points: points}, index) do
    {a0, cl0, cd0, cm0} = hd(points)
    {a1, cl1, cd1, cm1} = List.last(points)

    periodic =
      abs(a0 + 180) < 1.0e-3 and abs(a1 - 180) < 1.0e-3 and
        abs(cl0 - cl1) < 1.0e-4 and abs(cd0 - cd1) < 1.0e-4 and abs(cm0 - cm1) < 1.0e-4

    if periodic do
      []
    else
      [
        warning(
          :periodicity,
          index,
          nil,
          "polar #{index} endpoints are not periodic"
        )
      ]
    end
  end

  defp parameter_warnings(%Polar{params: params, points: points}, index) do
    derived = derived_slots(points, params)

    Enum.flat_map(derived, fn {slot, want} ->
      got = Enum.at(params, slot)

      if is_number(want) and is_number(got) and abs(got - want) > @param_tolerance do
        [
          warning(
            :parameter_mismatch,
            index,
            slot,
            "polar #{index} slot #{slot} is #{got}, table value is #{want}"
          )
        ]
      else
        []
      end
    end)
  end

  defp derived_slots(points, params) do
    inner =
      Enum.filter(points, fn {alpha, _, _, _} ->
        alpha >= -@inner_band and alpha <= @inner_band
      end)

    fit =
      Enum.filter(points, fn {alpha, _, _, _} ->
        alpha >= -@slope_band and alpha <= @slope_band
      end)

    %{
      1 => slope(fit),
      2 => coeff_at(points, 0.0, 1),
      3 => alpha_at_extreme(inner, 1, :min),
      4 => alpha_at_extreme(inner, 1, :max),
      7 => column_extreme(inner, 1, :max),
      11 => column_extreme(inner, 2, :min),
      21 => column_extreme(inner, 3, :max),
      22 => coeff_at(points, Enum.at(params, 19), 3),
      23 => coeff_at(points, Enum.at(params, 20), 3),
      24 => column_extreme(inner, 3, :min)
    }
  end

  defp slope(points) when length(points) < 2, do: nil

  defp slope(points) do
    n = length(points)
    sx = Enum.reduce(points, 0.0, fn {alpha, _, _, _}, acc -> acc + alpha end)
    sy = Enum.reduce(points, 0.0, fn {_, cl, _, _}, acc -> acc + cl end)
    sxy = Enum.reduce(points, 0.0, fn {alpha, cl, _, _}, acc -> acc + alpha * cl end)
    sxx = Enum.reduce(points, 0.0, fn {alpha, _, _, _}, acc -> acc + alpha * alpha end)
    den = n * sxx - sx * sx
    if abs(den) < 1.0e-12, do: nil, else: (n * sxy - sx * sy) / den
  end

  defp alpha_at_extreme([], _col, _which), do: nil

  defp alpha_at_extreme(points, col, which) do
    point = extreme_point(points, col, which)
    elem(point, 0)
  end

  defp column_extreme([], _col, _which), do: nil

  defp column_extreme(points, col, which) do
    point = extreme_point(points, col, which)
    elem(point, col)
  end

  defp extreme_point(points, col, :max), do: Enum.max_by(points, &elem(&1, col))
  defp extreme_point(points, col, :min), do: Enum.min_by(points, &elem(&1, col))

  defp coeff_at(_points, alpha, _col) when not is_number(alpha), do: nil

  defp coeff_at(points, alpha, col) do
    Enum.find_value(points, fn point ->
      if abs(elem(point, 0) - alpha) < 1.0e-4, do: elem(point, col)
    end)
  end

  defp error(code, polar, slot, message) do
    %Issue{code: code, severity: :error, polar: polar, slot: slot, message: message}
  end

  defp warning(code, polar, slot, message) do
    %Issue{code: code, severity: :warning, polar: polar, slot: slot, message: message}
  end
end
