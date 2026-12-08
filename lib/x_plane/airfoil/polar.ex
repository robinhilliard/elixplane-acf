defmodule XPlane.Airfoil.Polar do
  @moduledoc """
  One polar table within an `.afl` airfoil: the lift/drag/moment curve for a
  single Reynolds number.

    * `reynolds` - the Reynolds number (first value of the table's parameter
      line; typically in millions, e.g. `1.11`)
    * `params` - the full parameter line as a list of floats. This list stays
      the raw source for a byte-exact round-trip. The named readers below
      pick out the slots that decode for version 1110.
    * `points` - the swept curve as `{alpha, cl, cd, cm}` tuples, from roughly
      -180 deg to +180 deg
  """

  defstruct [:reynolds, :params, :points]

  @type point :: {float(), float(), float(), float()}
  @type t :: %__MODULE__{
          reynolds: float() | nil,
          params: [float()],
          points: [point()]
        }

  @doc "Slot 1: `dCl/dα` per degree."
  @spec cl_slope_per_deg(t()) :: float() | nil
  def cl_slope_per_deg(%__MODULE__{params: params}), do: Enum.at(params, 1)

  @doc "Slot 2: `Cl` at α = 0."
  @spec cl_at_zero_alpha(t()) :: float() | nil
  def cl_at_zero_alpha(%__MODULE__{params: params}), do: Enum.at(params, 2)

  @doc "Slot 3: α at minimum `Cl`."
  @spec alpha_cl_min(t()) :: float() | nil
  def alpha_cl_min(%__MODULE__{params: params}), do: Enum.at(params, 3)

  @doc "Slot 4: α at maximum `Cl`."
  @spec alpha_cl_max(t()) :: float() | nil
  def alpha_cl_max(%__MODULE__{params: params}), do: Enum.at(params, 4)

  @doc "Slot 7: maximum `Cl`."
  @spec cl_max(t()) :: float() | nil
  def cl_max(%__MODULE__{params: params}), do: Enum.at(params, 7)

  @doc "Slot 11: minimum `Cd`."
  @spec cd_min(t()) :: float() | nil
  def cd_min(%__MODULE__{params: params}), do: Enum.at(params, 11)

  @doc "Slot 21: maximum `Cm`."
  @spec cm_max(t()) :: float() | nil
  def cm_max(%__MODULE__{params: params}), do: Enum.at(params, 21)

  @doc "Slot 24: minimum `Cm`."
  @spec cm_min(t()) :: float() | nil
  def cm_min(%__MODULE__{params: params}), do: Enum.at(params, 24)
end
