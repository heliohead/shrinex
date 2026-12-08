defmodule UploadKit.UploadedFile do
  @moduledoc """
  Shrine's uploaded file data: `{id, storage, metadata, derivatives}`.

  Derivatives are kept as raw maps (`%{"thumb" => %{"id" => ..., "storage" => ...}}`)
  so records written by Shrine (Rails) or older Elixir ports load unchanged.
  A derivative without its own `"storage"` inherits the parent's.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field(:id, :string)
    field(:storage, :string)
    field(:metadata, :map, default: %{})
    field(:derivatives, :map)
  end

  def changeset(file, attrs) do
    file
    |> cast(attrs, [:id, :storage, :metadata, :derivatives])
    |> validate_required([:id, :storage])
  end

  def derivative(%__MODULE__{derivatives: %{} = derivatives} = file, name) do
    case Map.get(derivatives, to_string(name)) do
      %{"id" => id} = data ->
        %__MODULE__{
          id: id,
          storage: data["storage"] || file.storage,
          metadata: data["metadata"] || %{}
        }

      _ ->
        nil
    end
  end

  def derivative(_file, _name), do: nil

  def derivatives(%__MODULE__{derivatives: %{} = derivatives} = file) do
    derivatives
    |> Map.keys()
    |> Enum.map(&derivative(file, &1))
    |> Enum.reject(&is_nil/1)
  end

  def derivatives(_file), do: []

  def put_derivative(%__MODULE__{} = file, name, %__MODULE__{} = derivative) do
    %{file | derivatives: Map.put(file.derivatives || %{}, to_string(name), dump(derivative))}
  end

  def dump(%__MODULE__{} = file) do
    %{"id" => file.id, "storage" => file.storage, "metadata" => file.metadata}
  end

  def mime_type(%__MODULE__{metadata: metadata}), do: (metadata || %{})["mime_type"]
  def size(%__MODULE__{metadata: metadata}), do: (metadata || %{})["size"]
  def filename(%__MODULE__{metadata: metadata}), do: (metadata || %{})["filename"]
end
