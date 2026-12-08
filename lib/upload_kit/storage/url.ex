defmodule UploadKit.Storage.Url do
  @moduledoc """
  Read-only storage for files served by another host (e.g. a legacy Rails/Shrine app).

  Options: `:base_url` (required). Only `url/3` and `exists?/2` are meaningful.
  """

  @behaviour UploadKit.Storage

  alias UploadKit.Id

  @impl true
  def upload(_config, _source, _id), do: {:error, :read_only}

  @impl true
  def download(_config, _id, _destination), do: {:error, :read_only}

  @impl true
  def delete(_config, _id), do: :ok

  @impl true
  def exists?(_config, id), do: Id.valid?(id)

  @impl true
  def url(config, id, _opts) do
    :ok = Id.validate(id)
    String.trim_trailing(Keyword.fetch!(config, :base_url), "/") <> "/" <> id
  end
end
