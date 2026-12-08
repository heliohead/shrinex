defmodule UploadKit.SignatureTest do
  use ExUnit.Case, async: true

  alias UploadKit.Signature

  test "detects common types from headers" do
    assert Signature.from_header(<<0xFF, 0xD8, 0xFF, 0xE0>>) == :jpeg
    assert Signature.from_header(<<137, 80, 78, 71, 13, 10, 26, 10>>) == :png
    assert Signature.from_header("RIFF" <> <<0, 0, 0, 0>> <> "WEBP") == :webp
    assert Signature.from_header("ID3" <> <<4, 0>>) == :mp3
    assert Signature.from_header(<<0xFF, 0xFB, 0x90>>) == :mp3
    assert Signature.from_header(<<0, 0, 0, 24>> <> "ftypisom") == :mp4
    assert Signature.from_header("%PDF-1.7") == :pdf
    assert Signature.from_header("hello") == :unknown
  end
end
