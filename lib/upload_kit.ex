defmodule UploadKit do
  @moduledoc """
  Shrine-style uploads for Phoenix apps.

  Files are stored in named storages (`"cache"`, `"store"`, `"local"`...) and
  persisted as an `UploadKit.UploadedFile` using Shrine's data format:
  `%{id, storage, metadata, derivatives}`.

      defmodule MyApp.Uploads do
        use UploadKit, otp_app: :my_app
      end

      config :my_app, MyApp.Uploads,
        storages: %{
          "cache" => {UploadKit.Storage.FileSystem, directory: "var/uploads", url_prefix: "/uploads"},
          "store" => {UploadKit.Storage.S3, bucket: "b", region: "nyc3", prefix: "my_app/store", ...}
        }
  """

  alias UploadKit.UploadedFile

  defmacro __using__(opts) do
    otp_app = Keyword.fetch!(opts, :otp_app)

    quote do
      def storages, do: Application.fetch_env!(unquote(otp_app), __MODULE__)[:storages]

      def upload(path, storage, opts \\ []), do: UploadKit.upload(storages(), path, storage, opts)
      def promote(file, to \\ "store"), do: UploadKit.promote(storages(), file, to)
      def url(file, opts \\ []), do: UploadKit.url(storages(), file, opts)

      def derivative_url(file, name, opts \\ []),
        do: UploadKit.derivative_url(storages(), file, name, opts)

      def download(file, destination), do: UploadKit.download(storages(), file, destination)
      def delete(file), do: UploadKit.delete(storages(), file)
    end
  end

  def upload(storages, path, storage, opts \\ []) do
    id =
      Keyword.get_lazy(opts, :id, fn ->
        UploadKit.Id.generate(Keyword.get(opts, :prefix), path)
      end)

    {adapter, config} = fetch_storage!(storages, storage)

    with :ok <- adapter.upload(config, path, id) do
      {:ok, %UploadedFile{id: id, storage: storage, metadata: metadata(path, opts)}}
    end
  end

  def promote(_storages, %UploadedFile{storage: to} = file, to), do: {:ok, file}

  def promote(storages, %UploadedFile{} = file, to) do
    with {:ok, promoted} <- copy(storages, file, to),
         {:ok, derivatives} <- promote_derivatives(storages, file, to) do
      delete(storages, file)
      {:ok, %{promoted | derivatives: derivatives}}
    end
  end

  def url(storages, file, opts \\ [])
  def url(_storages, nil, opts), do: Keyword.get(opts, :default)

  def url(storages, %UploadedFile{id: id, storage: storage}, opts) do
    {adapter, config} = fetch_storage!(storages, storage)
    adapter.url(config, id, opts)
  end

  def derivative_url(storages, file, name, opts \\ []) do
    url(storages, UploadedFile.derivative(file, name) || file, opts)
  end

  def download(storages, %UploadedFile{id: id, storage: storage}, destination) do
    {adapter, config} = fetch_storage!(storages, storage)
    adapter.download(config, id, destination)
  end

  def delete(storages, %UploadedFile{} = file) do
    [file | UploadedFile.derivatives(file)]
    |> Enum.map(&delete_one(storages, &1))
    |> Enum.find(:ok, &(&1 != :ok))
  end

  defp delete_one(storages, %UploadedFile{id: id, storage: storage}) do
    {adapter, config} = fetch_storage!(storages, storage)
    adapter.delete(config, id)
  end

  defp copy(storages, %UploadedFile{} = file, to) do
    tmp = Path.join(System.tmp_dir!(), "upload_kit-" <> Ecto.UUID.generate())

    try do
      with :ok <- download(storages, file, tmp),
           {adapter, config} = fetch_storage!(storages, to),
           :ok <- adapter.upload(config, tmp, file.id) do
        {:ok, %{file | storage: to}}
      end
    after
      File.rm(tmp)
    end
  end

  defp promote_derivatives(_storages, %UploadedFile{derivatives: nil}, _to), do: {:ok, nil}

  defp promote_derivatives(storages, %UploadedFile{derivatives: derivatives} = file, to) do
    Enum.reduce_while(derivatives, {:ok, %{}}, fn {name, _data}, {:ok, acc} ->
      case copy(storages, UploadedFile.derivative(file, name), to) do
        {:ok, copied} -> {:cont, {:ok, Map.put(acc, name, UploadedFile.dump(copied))}}
        error -> {:halt, error}
      end
    end)
  end

  defp metadata(path, opts) do
    %{
      "filename" => Keyword.get(opts, :filename, Path.basename(path)),
      "size" => File.stat!(path).size,
      "mime_type" => Keyword.get_lazy(opts, :mime_type, fn -> MIME.from_path(path) end)
    }
    |> Map.merge(Keyword.get(opts, :metadata, %{}))
  end

  defp fetch_storage!(storages, name) do
    case Map.fetch(storages, name) do
      {:ok, {adapter, config}} -> {adapter, config}
      :error -> raise ArgumentError, "unknown upload storage #{inspect(name)}"
    end
  end
end
