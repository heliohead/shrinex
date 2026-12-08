defmodule UploadKit.MixProject do
  use Mix.Project

  def project do
    [
      app: :upload_kit,
      version: "0.1.0",
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp deps do
    [
      {:ecto, "~> 3.12"},
      {:req, "~> 0.5"},
      {:mime, "~> 2.0"},
      {:plug, "~> 1.16"}
    ]
  end
end
