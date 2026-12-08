defmodule UploadKit.UploadedFileTest do
  use ExUnit.Case, async: true

  alias UploadKit.UploadedFile

  @shrine_data %{
    "id" => "campaign--1.webp",
    "storage" => "store",
    "metadata" => %{"filename" => "a.png", "size" => 10, "mime_type" => "image/webp"},
    "derivatives" => %{"thumb" => %{"id" => "campaign-thumb--1.webp", "metadata" => %{}}}
  }

  test "loads Shrine data and resolves derivatives inheriting storage" do
    file = Ecto.Changeset.apply_changes(UploadedFile.changeset(%UploadedFile{}, @shrine_data))

    assert UploadedFile.mime_type(file) == "image/webp"

    assert %UploadedFile{id: "campaign-thumb--1.webp", storage: "store"} =
             UploadedFile.derivative(file, :thumb)

    assert UploadedFile.derivative(file, :missing) == nil
  end

  test "put_derivative round-trips through dump" do
    file = %UploadedFile{id: "a.mp3", storage: "cache"}

    file =
      UploadedFile.put_derivative(file, :preview, %UploadedFile{
        id: "b.mp3",
        storage: "cache",
        metadata: %{}
      })

    assert [%UploadedFile{id: "b.mp3"}] = UploadedFile.derivatives(file)
  end
end
