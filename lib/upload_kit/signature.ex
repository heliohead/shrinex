defmodule UploadKit.Signature do
  @moduledoc "Magic-byte file type detection. Detects container type only; it does not prove the file is valid."

  @read_bytes 16

  def detect(path) do
    case File.open(path, [:read, :binary], &IO.binread(&1, @read_bytes)) do
      {:ok, header} when is_binary(header) -> from_header(header)
      _ -> :unknown
    end
  end

  def is?(path, types), do: detect(path) in List.wrap(types)

  def from_header(<<0xFF, 0xD8, 0xFF, _::binary>>), do: :jpeg
  def from_header(<<137, 80, 78, 71, 13, 10, 26, 10, _::binary>>), do: :png
  def from_header(<<"RIFF", _::binary-size(4), "WEBP", _::binary>>), do: :webp
  def from_header(<<"RIFF", _::binary-size(4), "WAVE", _::binary>>), do: :wav
  def from_header(<<"%PDF-", _::binary>>), do: :pdf
  def from_header(<<"ID3", _::binary>>), do: :mp3
  def from_header(<<0xFF, b, _::binary>>) when b in [0xFB, 0xF3, 0xF2, 0xE3], do: :mp3
  def from_header(<<"OggS", _::binary>>), do: :ogg
  def from_header(<<_::32, "ftyp", "M4A ", _::binary>>), do: :m4a
  def from_header(<<_::32, "ftyp", _::binary>>), do: :mp4
  def from_header(_header), do: :unknown
end
