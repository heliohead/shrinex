defmodule ShrinexTest do
  use ExUnit.Case, async: true

  alias Shrinex.Storage.{FileSystem, S3}
  alias Shrinex.UploadedFile

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    source = Path.join(dir, "song.mp3")
    File.write!(source, "ID3fake")

    s3 = [
      bucket: "shared",
      region: "nyc3",
      prefix: "my_app/store",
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
             Shrinex.upload(storages, source, "cache", prefix: "jingle", filename: "Song.mp3")

    assert file.storage == "cache"
    assert file.id =~ ~r/^jingle--.+\.mp3$/
    assert file.metadata == %{"filename" => "Song.mp3", "size" => 7, "mime_type" => "audio/mpeg"}
    assert Shrinex.url(storages, file) == "/uploads/" <> file.id
    {FileSystem, cache} = storages["cache"]
    assert :ok = Shrinex.delete(storages, file)
    refute FileSystem.exists?(cache, file.id)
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

    {:ok, file} = Shrinex.upload(storages, source, "cache", prefix: "track")
    {:ok, preview} = Shrinex.upload(storages, source, "cache", prefix: "track-preview")
    file = UploadedFile.put_derivative(file, :preview, preview)

    assert {:ok, promoted} = Shrinex.promote(storages, file, "store")
    assert promoted.storage == "store"
    assert UploadedFile.derivative(promoted, :preview).storage == "store"

    assert_received {:s3, "PUT", path, "ID3fake"}
    assert path == "/my_app/store/" <> file.id
    assert_received {:s3, "PUT", _, "ID3fake"}
    refute File.exists?(Path.join([Path.dirname(source), "cache", file.id]))

    url = URI.parse(Shrinex.url(storages, promoted))
    assert url.host == "shared.nyc3.digitaloceanspaces.com"
    assert url.path == "/my_app/store/" <> file.id
    assert URI.decode_query(url.query)["X-Amz-Expires"] == "3600"
  end

  test "keeps cached files and skips derivatives when the original upload fails", %{
    source: source,
    storages: storages
  } do
    {file, preview} = cached_upload_with_preview(storages, source)
    {FileSystem, cache} = storages["cache"]

    expect_upload(file.id, 503)

    assert {:error, :upload_failed} = Shrinex.promote(storages, file, "store")
    assert File.read!(FileSystem.path(cache, file.id)) == "ID3fake"
    assert File.read!(FileSystem.path(cache, preview.id)) == "preview"
    Req.Test.verify!(__MODULE__)
  end

  test "retries promotion with the same object keys after a derivative upload fails", %{
    source: source,
    storages: storages
  } do
    {file, preview} = cached_upload_with_preview(storages, source)
    {FileSystem, cache} = storages["cache"]

    expect_upload(file.id, 200)
    expect_upload(preview.id, 503)

    assert {:error, :upload_failed} = Shrinex.promote(storages, file, "store")
    Req.Test.verify!(__MODULE__)
    assert File.read!(FileSystem.path(cache, file.id)) == "ID3fake"
    assert File.read!(FileSystem.path(cache, preview.id)) == "preview"

    expect_upload(file.id, 200)
    expect_upload(preview.id, 200)

    assert {:ok, promoted} = Shrinex.promote(storages, file, "store")
    Req.Test.verify!(__MODULE__)
    assert promoted.id == file.id
    assert promoted.storage == "store"
    assert %{id: preview_id, storage: "store"} = UploadedFile.derivative(promoted, :preview)
    assert preview_id == preview.id
    refute FileSystem.exists?(cache, file.id)
    refute FileSystem.exists?(cache, preview.id)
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

  defp cached_upload_with_preview(storages, source) do
    preview_source = Path.join(Path.dirname(source), "preview.mp3")
    File.write!(preview_source, "preview")

    {:ok, file} = Shrinex.upload(storages, source, "cache", id: "track.mp3")
    {:ok, preview} = Shrinex.upload(storages, preview_source, "cache", id: "preview.mp3")
    {UploadedFile.put_derivative(file, :preview, preview), preview}
  end

  defp expect_upload(id, status) do
    Req.Test.expect(__MODULE__, fn conn ->
      assert conn.method == "PUT"
      assert conn.request_path == "/my_app/store/" <> id
      Plug.Conn.send_resp(conn, status, "")
    end)
  end
end
