defmodule XPlane.Acf.ValidateTest do
  use ExUnit.Case, async: true

  alias XPlane.Acf.{Part, Validate}
  alias XPlane.Acf.Validate.Issue

  test "a wing whose element array is shorter than _els is refused" do
    assert {:error, issues} =
             acf([
               {"_wing/10/_els", "10"},
               {"_wing/10/_flap1/count", "4"},
               {"_wing/10/_flap1/0", "0"}
             ])
             |> XPlane.Acf.parse()

    assert %Issue{
             code: :element_array_short,
             slot: 10,
             els: 10,
             array: "_flap1",
             count: 4,
             message: message
           } = Enum.find(issues, &(&1.array == "_flap1"))

    assert message =~ "Plane Maker"
    assert message =~ "cold-load"
    assert message =~ "wing tab"

    assert {:error, [%Issue{code: :element_count, slot: 2, els: 0, message: message}]} =
             acf([{"_wing/2/_els", "0"}]) |> XPlane.Acf.parse()

    assert message =~ "outside 1..10"
    assert message =~ "at most 10 long"
  end

  test "read! raises the explanation" do
    path = Path.join(System.tmp_dir!(), "acf_refuse_#{System.unique_integer([:positive])}.acf")

    File.write!(
      path,
      acf([
        {"_wing/10/_els", "10"},
        {"_wing/10/_flap1/count", "4"}
      ])
    )

    on_exit(fn -> File.rm(path) end)

    assert_raise RuntimeError,
                 ~r/refused #{Regex.escape(path)}.*Plane Maker's cold-load mesh/s,
                 fn ->
                   XPlane.Acf.read!(path)
                 end
  end

  test "a wing with _els and no element arrays loads" do
    text = acf([{"_wing/2/_els", "4"}])
    assert {:ok, doc} = XPlane.Acf.parse(text)
    assert {:ok, ^doc} = Validate.wing_elements(doc)
    assert XPlane.Acf.to_string(doc) == text
  end

  test "a wing with _els inside a long enough array loads" do
    text =
      acf([
        {"_wing/10/_els", "4"},
        {"_wing/10/_flap1/count", "10"},
        {"_wing/10/_incidence/count", "10"},
        {"_wing/10/_flap1_crat/count", "10"}
      ])

    assert {:ok, doc} = XPlane.Acf.parse(text)
    assert {:ok, ^doc} = Validate.wing_elements(doc)
    assert XPlane.Acf.to_string(doc) == text
  end

  test "a chord-ratio array is checked when it is present" do
    assert {:error, [%Issue{code: :element_array_short, array: "_flap1_crat", count: 2}]} =
             acf([
               {"_wing/1/_els", "3"},
               {"_wing/1/_flap1_crat/count", "2"}
             ])
             |> XPlane.Acf.parse()
  end

  test "_s_dim below 1 is refused" do
    assert {:error, [%Issue{code: :station_count, slot: 3, count: 0, message: message}]} =
             acf([{"_part/3/_s_dim", "0"}]) |> XPlane.Acf.parse()

    assert message =~ "at least 1"
  end

  test "_s_dim past the written stations is refused" do
    assert {:error,
            [%Issue{code: :station_count, slot: 3, count: 2, station: 0, message: message}]} =
             acf([
               {"_part/3/_s_dim", "2"},
               {"_part/3/_geo_xyz/0,0,0", "1"},
               {"_part/3/_geo_xyz/0,0,1", "2"},
               {"_part/3/_geo_xyz/0,0,2", "3"}
             ])
             |> XPlane.Acf.parse()

    assert message =~ "Plane Maker draws stations"
    assert message =~ "never written"
  end

  test "a gap in the active stations is refused" do
    assert {:error, [%Issue{code: :station_missing, slot: 5, station: 1, message: message}]} =
             acf([
               {"_part/5/_s_dim", "3"},
               {"_part/5/_geo_xyz/0,0,0", "1"},
               {"_part/5/_geo_xyz/0,0,1", "1"},
               {"_part/5/_geo_xyz/0,0,2", "1"},
               {"_part/5/_geo_xyz/2,0,0", "1"},
               {"_part/5/_geo_xyz/2,0,1", "1"},
               {"_part/5/_geo_xyz/2,0,2", "1"}
             ])
             |> XPlane.Acf.parse()

    assert message =~ "no _geo_xyz point 0"
    assert message =~ "skip or jump"
  end

  test "stations padded past _s_dim still load" do
    text =
      acf([
        {"_part/4/_s_dim", "1"},
        {"_part/4/_geo_xyz/0,0,0", "1"},
        {"_part/4/_geo_xyz/0,0,1", "2"},
        {"_part/4/_geo_xyz/0,0,2", "3"},
        {"_part/4/_geo_xyz/3,0,0", "9"},
        {"_part/4/_geo_xyz/3,0,1", "9"},
        {"_part/4/_geo_xyz/3,0,2", "9"}
      ])

    assert {:ok, doc} = XPlane.Acf.parse(text)
    assert XPlane.Acf.to_string(doc) == text
  end

  test "crib, leading-edge offsets, and part stations are readable and lossless" do
    text =
      acf([
        {"_wing/1/_Croot", "5"},
        {"_wing/1/_crib_x_arm/0", "1.5"},
        {"_wing/1/_crib_y_arm/0", "2.5"},
        {"_wing/1/_crib_z_arm/0", "3.5"},
        {"_wing/1/_crib_x_arm/1", "4"},
        {"_wing/1/_crib_y_arm/1", "5"},
        {"_wing/1/_crib_z_arm/1", "6"},
        {"_wing/1/_c_off_for_RIB/0", "0"},
        {"_wing/1/_c_off_for_RIB/1", "0.25"},
        {"_part/1/_part_x", "1.5"},
        {"_part/1/_part_y", "2.5"},
        {"_part/1/_part_z", "3.5"},
        {"_part/1/_s_dim", "1"},
        {"_part/1/_r_dim", "2"},
        {"_part/1/_geo_xyz/0,0,0", "0"},
        {"_part/1/_geo_xyz/0,0,1", "1"},
        {"_part/1/_geo_xyz/0,0,2", "2"},
        {"_part/1/_geo_xyz/0,1,0", "3"},
        {"_part/1/_geo_xyz/0,1,1", "4"},
        {"_part/1/_geo_xyz/0,1,2", "5"}
      ])

    assert {:ok, doc} = XPlane.Acf.parse(text)
    assert XPlane.Acf.to_string(doc) == text

    aircraft = XPlane.Acf.aircraft(doc)
    wing = Enum.find(aircraft.wings, &(&1.index == 1))

    assert wing.crib == [
             %{x: 1.5, y: 2.5, z: 3.5},
             %{x: 4.0, y: 5.0, z: 6.0}
           ]

    assert wing.le_offsets == [0.0, 0.25]
    assert wing.part.origin == %{x: 1.5, y: 2.5, z: 3.5}
    assert wing.part.station_count == 1
    assert wing.part.ring_count == 2
    assert aircraft.parts |> Enum.map(& &1.index) == [1]

    assert Part.stations(doc, 1) == [
             [%{x: 0.0, y: 1.0, z: 2.0}, %{x: 3.0, y: 4.0, z: 5.0}]
           ]
  end

  defp acf(props) do
    body = Enum.map_join(props, "\n", fn {key, value} -> "P #{key} #{value}" end)

    """
    I
    1100 Version
    ACF
    PROPERTIES_BEGIN
    #{body}
    PROPERTIES_END
    """
  end
end
