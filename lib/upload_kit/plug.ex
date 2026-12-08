defmodule UploadKit.Plug do
  @moduledoc """
  Serves a `UploadKit.Storage.FileSystem` directory.

      plug UploadKit.Plug, at: "/uploads", storage: {MyApp.Uploads, "cache"}

  Unlike a bare `Plug.Static`, ids are validated by `UploadKit.Id` before touching disk.
  """

  @behaviour Plug

  alias UploadKit.Id

  @impl true
  def init(opts), do: Keyword.validate!(opts, [:at, :storage, only: nil])

  @impl true
  def call(%Plug.Conn{} = conn, opts) do
    at = Plug.Router.Utils.split(opts[:at])

    case conn.path_info do
      [_ | _] = path_info -> maybe_serve(conn, at, path_info, opts)
      _ -> conn
    end
  end

  defp maybe_serve(conn, at, path_info, opts) do
    if List.starts_with?(path_info, at) do
      serve(conn, Enum.join(Enum.drop(path_info, length(at)), "/"), opts)
    else
      conn
    end
  end

  defp serve(conn, id, opts) do
    {uploads, storage} = opts[:storage]
    {UploadKit.Storage.FileSystem, config} = Map.fetch!(uploads.storages(), storage)

    if Id.valid?(id) and allowed?(id, opts[:only]) and
         File.regular?(UploadKit.Storage.FileSystem.path(config, id)) do
      conn
      |> Plug.Conn.put_resp_content_type(MIME.from_path(id), nil)
      |> Plug.Conn.send_file(200, UploadKit.Storage.FileSystem.path(config, id))
      |> Plug.Conn.halt()
    else
      conn
    end
  end

  defp allowed?(_id, nil), do: true
  defp allowed?(id, prefixes), do: String.starts_with?(id, prefixes)
end
