defmodule UploadKit.Storage do
  @moduledoc "Shrine storage contract. `config` is the keyword list given in the storage registry."

  @callback upload(config :: keyword, source_path :: Path.t(), id :: String.t()) ::
              :ok | {:error, term}
  @callback download(config :: keyword, id :: String.t(), destination :: Path.t()) ::
              :ok | {:error, term}
  @callback delete(config :: keyword, id :: String.t()) :: :ok | {:error, term}
  @callback exists?(config :: keyword, id :: String.t()) :: boolean
  @callback url(config :: keyword, id :: String.t(), opts :: keyword) :: String.t()
end
