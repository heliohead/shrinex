defmodule Shrinex.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/heliohead/shrinex"

  def project do
    [
      app: :shrinex,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description:
        "Shrine-inspired file uploads for Elixir: named storages (file system, S3/Spaces), cache-to-store promotion and derivatives.",
      package: package(),
      docs: docs(),
      source_url: @source_url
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
      {:plug, "~> 1.16"},
      {:ex_doc, "~> 0.38", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url, "Shrine (Ruby)" => "https://shrinerb.com"},
      files: ~w(lib mix.exs README.md LICENSE .formatter.exs)
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "LICENSE"],
      source_ref: "v#{@version}"
    ]
  end
end
