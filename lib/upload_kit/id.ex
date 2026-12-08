defmodule UploadKit.Id do
  @moduledoc "Generates and validates storage ids (object keys relative to a storage)."

  @segment ~r/^[A-Za-z0-9][A-Za-z0-9._-]*$/

  def generate(prefix, path_or_ext) do
    base = Enum.join(Enum.reject([prefix, Ecto.UUID.generate()], &is_nil/1), "--")

    case extension(path_or_ext) do
      "" -> base
      ext -> base <> "." <> ext
    end
  end

  def valid?(id) when is_binary(id) and byte_size(id) in 1..512 do
    segments = String.split(id, "/")
    Enum.all?(segments, &(Regex.match?(@segment, &1) and not String.contains?(&1, "..")))
  end

  def valid?(_id), do: false

  def validate(id) do
    if valid?(id), do: :ok, else: {:error, :invalid_id}
  end

  defp extension(path_or_ext) do
    path_or_ext
    |> to_string()
    |> Path.extname()
    |> case do
      "" -> path_or_ext |> to_string() |> String.trim_leading(".")
      ext -> String.trim_leading(ext, ".")
    end
    |> String.downcase()
    |> then(&if Regex.match?(~r/^[a-z0-9]{1,10}$/, &1), do: &1, else: "")
  end
end
