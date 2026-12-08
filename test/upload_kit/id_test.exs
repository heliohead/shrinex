defmodule UploadKit.IdTest do
  use ExUnit.Case, async: true

  alias UploadKit.Id

  test "generates prefixed uuid ids keeping a safe extension" do
    assert Id.generate("jingle", "/tmp/Song.MP3") =~ ~r/^jingle--[0-9a-f-]{36}\.mp3$/
    assert Id.generate(nil, "webp") =~ ~r/^[0-9a-f-]{36}\.webp$/
    assert Id.generate("x", "/tmp/noext") =~ ~r/^x--[0-9a-f-]{36}$/
  end

  test "rejects traversal and unsafe ids" do
    assert Id.valid?("a/b--1.mp3")
    refute Id.valid?("../etc/passwd")
    refute Id.valid?("/abs")
    refute Id.valid?("a//b")
    refute Id.valid?("a/..b")
    refute Id.valid?("")
    refute Id.valid?(nil)
  end
end
