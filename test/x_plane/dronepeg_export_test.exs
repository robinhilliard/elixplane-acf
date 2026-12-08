defmodule XPlane.DronepegExportTest do
  use ExUnit.Case, async: true

  @fixture_root Path.expand("../../../dronepeg/test/fixtures/dronepeg-export", __DIR__)
  @acf Path.join(@fixture_root, "dronepeg.acf")

  if File.exists?(@acf) do
    @tag :dronepeg_export
    test "parse dronepeg-export fixture when present" do
      aircraft =
        @acf
        |> XPlane.Acf.read!()
        |> XPlane.Acf.aircraft()
        |> XPlane.Acf.load_airfoils(base: @fixture_root)

      assert aircraft.name == "dronepeg"
      assert aircraft.icao == "DRPG"
      assert length(aircraft.wings) >= 1

      foil_names =
        aircraft.wings
        |> Enum.flat_map(fn w -> Map.values(w.airfoils) end)
        |> Enum.map(& &1.name)
        |> Enum.uniq()
        |> Enum.sort()

      assert "dronepeg-wing-root" in foil_names
      assert "dronepeg-0010" in foil_names
    end
  else
    @tag :skip
    test "parse dronepeg-export fixture when present" do
      :ok
    end
  end
end
