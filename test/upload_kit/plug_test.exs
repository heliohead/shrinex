defmodule UploadKit.PlugTest do
  use ExUnit.Case, async: false
  import Plug.Test

  @moduletag :tmp_dir

  defmodule Uploads do
    def storages, do: Application.fetch_env!(:upload_kit, :plug_test_storages)
  end

  setup %{tmp_dir: dir} do
    File.write!(Path.join(dir, "jingle--1.mp3"), "ID3")
    File.write!(Path.join(dir, "secret.txt"), "nope")

    Application.put_env(:upload_kit, :plug_test_storages, %{
      "cache" => {UploadKit.Storage.FileSystem, directory: dir}
    })

    on_exit(fn -> Application.delete_env(:upload_kit, :plug_test_storages) end)
    %{opts: UploadKit.Plug.init(at: "/uploads", storage: {Uploads, "cache"}, only: ["jingle--"])}
  end

  test "serves allowed files with their content type", %{opts: opts} do
    conn = UploadKit.Plug.call(conn(:get, "/uploads/jingle--1.mp3"), opts)

    assert conn.halted
    assert conn.status == 200
    assert Plug.Conn.get_resp_header(conn, "content-type") == ["audio/mpeg"]
  end

  test "passes through disallowed, missing or traversal paths", %{opts: opts} do
    for path <- [
          "/uploads/secret.txt",
          "/uploads/jingle--2.mp3",
          "/uploads/../jingle--1.mp3",
          "/other"
        ] do
      refute UploadKit.Plug.call(conn(:get, path), opts).halted
    end
  end
end
