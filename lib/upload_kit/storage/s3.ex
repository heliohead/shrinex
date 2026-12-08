defmodule UploadKit.Storage.S3 do
  @moduledoc """
  S3-compatible storage (DigitalOcean Spaces by default) signed with Req's `aws_sigv4`.

  Options:
    * `:bucket`, `:region`, `:access_key_id`, `:secret_access_key` (required)
    * `:prefix` — key prefix isolating an app inside a shared bucket (e.g. `"som_da_loja/store"`)
    * `:endpoint` — defaults to `"https://{bucket}.{region}.digitaloceanspaces.com"`
    * `:url_expires_in` — presigned URL lifetime in seconds (default 3600)
    * `:max_download` — byte cap for `download/3` (default 100 MB)
    * `:req_options` — merged into every request (e.g. `plug: {Req.Test, MyStub}`)

  Objects are private; `url/3` returns a presigned GET URL, which supports HTTP Range.
  """

  @behaviour UploadKit.Storage

  alias UploadKit.Id

  @impl true
  def upload(config, source, id) do
    headers = [
      {"content-type", MIME.from_path(id)},
      {"content-length", to_string(File.stat!(source).size)}
    ]

    request(config, :put, id, body: File.stream!(source, 64_000), headers: headers)
    |> to_result(:upload_failed)
  end

  @impl true
  def download(config, id, destination) do
    max = Keyword.get(config, :max_download, 100_000_000)

    File.open(destination, [:write, :binary], fn device ->
      request(config, :get, id, into: &write_chunk(&1, &2, device, max))
    end)
    |> case do
      {:ok, {:ok, %{status: 200}}} -> :ok
      _ -> discard(destination)
    end
  end

  defp discard(destination) do
    File.rm(destination)
    {:error, :download_failed}
  end

  @impl true
  def delete(config, id), do: request(config, :delete, id) |> to_result(:delete_failed)

  @impl true
  def exists?(config, id) do
    match?({:ok, %{status: 200}}, request(config, :head, id))
  end

  @impl true
  def url(config, id, opts) do
    Req.Utils.aws_sigv4_url(
      credentials(config) ++
        [
          method: :get,
          url: object_url(config, id),
          datetime: DateTime.utc_now(),
          expires: Keyword.get(opts, :expires_in, Keyword.get(config, :url_expires_in, 3600))
        ]
    )
  end

  defp request(config, method, id, options \\ []) do
    with :ok <- Id.validate(id) do
      [
        method: method,
        url: object_url(config, id),
        aws_sigv4: credentials(config),
        retry: :transient,
        redirect: false,
        decode_body: false,
        receive_timeout: 60_000
      ]
      |> Keyword.merge(Keyword.get(config, :req_options, []))
      |> Keyword.merge(options)
      |> Req.request()
    end
  end

  defp write_chunk({:data, data}, {req, %{status: 200} = resp}, device, max) do
    written = Req.Response.get_private(resp, :upload_kit_bytes, 0) + byte_size(data)

    if written <= max do
      IO.binwrite(device, data)
      {:cont, {req, Req.Response.put_private(resp, :upload_kit_bytes, written)}}
    else
      {:halt, {req, %{resp | status: 413}}}
    end
  end

  defp write_chunk({:data, _data}, acc, _device, _max), do: {:cont, acc}

  defp to_result({:ok, %{status: status}}, _reason) when status in 200..299, do: :ok
  defp to_result({:error, :invalid_id} = error, _reason), do: error
  defp to_result(_response, reason), do: {:error, reason}

  defp object_url(config, id) do
    key = Enum.join(Enum.reject([Keyword.get(config, :prefix), id], &(&1 in [nil, ""])), "/")
    endpoint(config) <> "/" <> key
  end

  defp endpoint(config) do
    Keyword.get_lazy(config, :endpoint, fn ->
      "https://#{Keyword.fetch!(config, :bucket)}.#{Keyword.fetch!(config, :region)}.digitaloceanspaces.com"
    end)
  end

  defp credentials(config) do
    Keyword.take(config, [:access_key_id, :secret_access_key, :region]) ++ [service: :s3]
  end
end
