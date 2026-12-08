defmodule XPlane.Test.AirfoilGrid do
  @moduledoc false

  alias XPlane.Airfoil.Validate

  @doc """
  A structurally valid v1110 airfoil.

  `Cl` is `0.11 * alpha` on the ±20° band and 0 outside it. `Cd` is 0.02 and
  `Cm` is -0.01 everywhere. The default parameter line matches that curve.
  Pass `params:` as a list of 25 floats to override it.
  """
  def v1110(opts \\ []) do
    reynolds = Keyword.get(opts, :reynolds, 0.28)
    params = Keyword.get(opts, :params, default_params(reynolds))
    alphas = Validate.canonical_alphas()

    rows =
      Enum.map_join(alphas, "\n", fn alpha ->
        "#{fmt(alpha)} #{fmt(cl(alpha))} 0.02 -0.01"
      end)

    shape = Enum.map_join(1..14, "\n", fn _ -> "0.0 0.0" end)

    """
    I
    1110 Version
    1234 device type code
    0.120000
    0.750000
    #{shape}
    1
    #{Enum.map_join(params, " ", &fmt/1)}
    alpha cl cd cm:
    #{rows}
    """
  end

  def cl(alpha) when alpha >= -20 and alpha <= 20, do: 0.11 * alpha
  def cl(_alpha), do: 0.0

  def default_params(reynolds) do
    params = List.duplicate(0.0, 25)

    params
    |> List.replace_at(0, reynolds)
    |> List.replace_at(1, 0.11)
    |> List.replace_at(2, 0.0)
    |> List.replace_at(3, -20.0)
    |> List.replace_at(4, 20.0)
    |> List.replace_at(7, 2.2)
    |> List.replace_at(11, 0.02)
    |> List.replace_at(19, 0.0)
    |> List.replace_at(20, 5.0)
    |> List.replace_at(21, -0.01)
    |> List.replace_at(22, -0.01)
    |> List.replace_at(23, -0.01)
    |> List.replace_at(24, -0.01)
  end

  defp fmt(n) when is_integer(n), do: fmt(n * 1.0)
  defp fmt(n) when is_float(n), do: :erlang.float_to_binary(n, [:compact, decimals: 8])
end
