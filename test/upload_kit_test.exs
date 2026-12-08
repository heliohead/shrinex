defmodule UploadKitTest do
  use ExUnit.Case, async: true

  alias UploadKit.Storage.{FileSystem, S3}
  alias UploadKit.UploadedFile

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    source = Path.join(dir, "song.mp3")
    File.write!(source, "ID3fake")

    s3 = [
      bucket: "shared",
      region: "nyc3",
      prefix: "som_da_loja/store",
      access_key_id: "key",
      secret_access_key: "secret",
      req_options: [plug: {Req.Test, __MODULE__}, retry: false]
    ]

    storages = %{
      "cache" => {FileSystem, directory: Path.join(dir, "cache"), url_prefix: "/uploads"},
      "store" => {S3, s3}
    }

    %{source: source, storages: storages}
  end

  test "uploads to a file system storage with Shrine metadata", %{
    source: source,
    storages: storages
  } do
    assert {:ok, file} =
             UploadKit.upload(storages, source, "cache", prefix: "jingle", filename: "Song.mp3")

    assert file.storage == "cache"
    assert file.id =~ ~r/^jingle--.+\.mp3$/
    assert file.metadata == %{"filename" => "Song.mp3", "size" => 7, "mime_type" => "audio/mpeg"}
    assert UploadKit.url(storages, file) == "/uploads/" <> file.id
    assert :ok = UploadKit.delete(storages, file)
  end

  test "promotes cache to S3 with derivatives under the prefix", %{
    source: source,
    storages: storages
  } do
    owner = self()

    Req.Test.stub(__MODULE__, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(owner, {:s3, conn.method, conn.request_path, body})
      Plug.Conn.send_resp(conn, 200, "")
    end)

    {:ok, file} = UploadKit.upload(storages, source, "cache", prefix: "track")
    {:ok, preview} = UploadKit.upload(storages, source, "cache", prefix: "track-preview")
    file = UploadedFile.put_derivative(file, :preview, preview)

    assert {:ok, promoted} = UploadKit.promote(storages, file, "store")
    assert promoted.storage == "store"
    assert UploadedFile.derivative(promoted, :preview).storage == "store"

    assert_received {:s3, "PUT", path, "ID3fake"}
    assert path == "/som_da_loja/store/" <> file.id
    assert_received {:s3, "PUT", _, "ID3fake"}
    refute File.exists?(Path.join([Path.dirname(source), "cache", file.id]))

    url = URI.parse(UploadKit.url(storages, promoted))
    assert url.host == "shared.nyc3.digitaloceanspaces.com"
    assert url.path == "/som_da_loja/store/" <> file.id
    assert URI.decode_query(url.query)["X-Amz-Expires"] == "3600"
  end

  test "S3 download respects max size", %{tmp_dir: dir, storages: storages} do
    Req.Test.stub(__MODULE__, &Plug.Conn.send_resp(&1, 200, String.duplicate("a", 100)))
    {S3, config} = storages["store"]
    destination = Path.join(dir, "out")

    assert :ok = S3.download(config, "a.mp3", destination)
    assert File.read!(destination) == String.duplicate("a", 100)

    assert {:error, :download_failed} =
             S3.download(Keyword.put(config, :max_download, 10), "a.mp3", destination)

    refute File.exists?(destination)
  end

  test "storages reject unsafe ids", %{source: source, storages: storages} do
    {FileSystem, config} = storages["cache"]
    {S3, s3} = storages["store"]

    assert {:error, :invalid_id} = FileSystem.upload(config, source, "../escape.mp3")
    assert {:error, :invalid_id} = S3.delete(s3, "../escape.mp3")
  end
end
