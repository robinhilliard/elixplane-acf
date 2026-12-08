defmodule XPlane.Airfoil do
  @moduledoc """
  Read and write X-Plane `.afl` airfoil files.

  An airfoil is the lift/drag/moment definition referenced by a wing in a
  `.acf` (see `XPlane.Acf.Wing`). Parsing preserves the whole file for a
  byte-exact round-trip while also exposing structured data:

      {:ok, foil} = XPlane.Airfoil.read("airfoils/clark-y_9.afl")
      foil.version                       #=> 1110
      length(foil.polars)                #=> 3
      hd(foil.polars).reynolds           #=> 0.28
      hd(foil.polars).points |> hd()     #=> {-180.0, 0.2255, 0.047, 0.05637}

  Editing at the whole-file level is lossless: parse, then `write/2` reproduces
  the source exactly unless you replace `lines`. Use `XPlane.Acf.load_airfoils/2`
  to resolve and attach airfoils to an aircraft's wings.
  """

  import Kernel, except: [to_string: 1]

  alias XPlane.Airfoil.{Encoder, Parser, Validate}

  defstruct [
    :byte_order,
    :version,
    :version_label,
    :device_line,
    :thickness,
    :shape_points,
    :polars,
    :lines,
    :eol,
    :trailing_newline,
    :source_path,
    :name
  ]

  @type t :: %__MODULE__{
          byte_order: String.t(),
          version: integer(),
          version_label: String.t(),
          device_line: String.t(),
          thickness: float() | nil,
          shape_points: [{float(), float()}] | nil,
          polars: [XPlane.Airfoil.Polar.t()],
          lines: [String.t()],
          eol: String.t(),
          trailing_newline: boolean(),
          source_path: String.t() | nil,
          name: String.t() | nil
        }

  @doc """
  Parse `.afl` contents from a string.

  A version 1110 airfoil that fails `XPlane.Airfoil.Validate.structure/1`
  comes back as `{:error, [XPlane.Airfoil.Validate.Issue.t()]}`.
  """
  @spec parse(String.t()) :: {:ok, t()} | {:error, term()}
  def parse(content) when is_binary(content) do
    with {:ok, airfoil} <- Parser.parse_string(content) do
      Validate.structure(airfoil)
    end
  end

  @doc """
  Read and parse a `.afl` file from disk.

  A version 1110 airfoil that fails `XPlane.Airfoil.Validate.structure/1`
  comes back as `{:error, [XPlane.Airfoil.Validate.Issue.t()]}`.
  """
  @spec read(Path.t()) :: {:ok, t()} | {:error, term()}
  def read(path) do
    with {:ok, airfoil} <- Parser.parse_file(path) do
      Validate.structure(airfoil)
    end
  end

  @doc "Structural checks for a version 1110 airfoil. See `XPlane.Airfoil.Validate.structure/1`."
  @spec validate(t()) :: {:ok, t()} | {:error, [XPlane.Airfoil.Validate.Issue.t()]}
  defdelegate validate(airfoil), to: Validate, as: :structure

  @doc "Parameter-line and periodicity warnings. See `XPlane.Airfoil.Validate.warnings/1`."
  @spec warnings(t()) :: [XPlane.Airfoil.Validate.Issue.t()]
  defdelegate warnings(airfoil), to: Validate

  defp refusal(path, reasons) when is_list(reasons) do
    detail =
      Enum.map_join(reasons, "\n", fn
        %{message: message} when is_binary(message) -> message
        other -> inspect(other)
      end)

    "refused #{path}:\n#{detail}"
  end

  defp refusal(path, reason), do: "could not read #{path}: #{inspect(reason)}"

  @doc "Read a `.afl` file, raising on error."
  @spec read!(Path.t()) :: t()
  def read!(path) do
    case read(path) do
      {:ok, airfoil} -> airfoil
      {:error, reason} -> raise refusal(path, reason)
    end
  end

  @doc "Encode an airfoil back to `.afl` text (binary)."
  @spec to_string(t()) :: String.t()
  defdelegate to_string(airfoil), to: Encoder

  @doc "Encode an airfoil back to `.afl` text (iodata)."
  @spec to_iodata(t()) :: iodata()
  defdelegate to_iodata(airfoil), to: Encoder

  @doc "Write an airfoil to disk."
  @spec write(t(), Path.t()) :: :ok | {:error, term()}
  def write(%__MODULE__{} = airfoil, path), do: File.write(path, Encoder.to_iodata(airfoil))

  @doc "Write an airfoil to disk, raising on error."
  @spec write!(t(), Path.t()) :: t()
  def write!(%__MODULE__{} = airfoil, path) do
    case write(airfoil, path) do
      :ok -> airfoil
      {:error, reason} -> raise "could not write #{inspect(path)}: #{inspect(reason)}"
    end
  end
end
