defmodule UploadKit.Storage.FileSystem do
  @moduledoc """
  Local directory storage.

  Options: `:directory` (required), `:url_prefix` (default `"/uploads"`).
  The directory must be a persistent volume in production.
  """

  @behaviour UploadKit.Storage

  alias UploadKit.Id

  @impl true
  def upload(config, source, id) do
    with :ok <- Id.validate(id),
         path = path(config, id),
         :ok <- File.mkdir_p(Path.dirname(path)) do
      File.cp(source, path)
    end
  end

  @impl true
  def download(config, id, destination) do
    with :ok <- Id.validate(id) do
      File.cp(path(config, id), destination)
    end
  end

  @impl true
  def delete(config, id) do
    with :ok <- Id.validate(id) do
      case File.rm(path(config, id)) do
        {:error, :enoent} -> :ok
        result -> result
      end
    end
  end

  @impl true
  def exists?(config, id), do: Id.valid?(id) and File.regular?(path(config, id))

  @impl true
  def url(config, id, _opts) do
    :ok = Id.validate(id)
    Keyword.get(config, :url_prefix, "/uploads") <> "/" <> id
  end

  def path(config, id), do: Path.join(Path.expand(Keyword.fetch!(config, :directory)), id)
end
