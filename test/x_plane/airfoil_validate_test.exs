defmodule XPlane.AirfoilValidateTest do
  use ExUnit.Case, async: true

  alias XPlane.Airfoil.Polar
  alias XPlane.Airfoil.Validate.Issue
  alias XPlane.Test.AirfoilGrid

  test "named readers return the parameter slots" do
    {:ok, foil} = XPlane.Airfoil.parse(AirfoilGrid.v1110())
    polar = hd(foil.polars)

    assert Polar.cl_slope_per_deg(polar) == 0.11
    assert Polar.cl_at_zero_alpha(polar) == 0.0
    assert Polar.alpha_cl_min(polar) == -20.0
    assert Polar.alpha_cl_max(polar) == 20.0
    assert Polar.cl_max(polar) == 2.2
    assert Polar.cd_min(polar) == 0.02
    assert Polar.cm_max(polar) == -0.01
    assert Polar.cm_min(polar) == -0.01
  end

  test "a parameter slot that disagrees with the table is a warning, and the file still loads" do
    params = List.replace_at(AirfoilGrid.default_params(0.28), 1, 0.5)
    assert {:ok, foil} = XPlane.Airfoil.parse(AirfoilGrid.v1110(params: params))

    assert [
             %Issue{
               code: :parameter_mismatch,
               severity: :warning,
               polar: 0,
               slot: 1,
               message: message
             }
           ] =
             XPlane.Airfoil.warnings(foil)

    assert message =~ "Airfoil Maker"
    assert message =~ "rewrites the ±20° rows"
  end

  test "a version 900 airfoil is not held to the v1110 grid" do
    text = """
    I
    900 version
    1234 device type code
    9.00000 0.13000 0.75 0.5
    alpha cl cd cm:
    -180.0 -0.375 0.011 -0.076
    0.0 0.5 0.01 -0.04
    180.0 -0.375 0.011 -0.076
    """

    assert {:ok, foil} = XPlane.Airfoil.parse(text)
    assert XPlane.Airfoil.warnings(foil) == []
  end
end
