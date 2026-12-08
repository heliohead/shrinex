# Shrinex

File uploads for Elixir/Phoenix, inspired by [Shrine](https://shrinerb.com).
Shrinex is not affiliated with the Shrine project. It reuses Shrine's concepts and its
uploaded-file data format, so records written by Shrine (Rails) load unchanged.

## Installation

```elixir
def deps do
  [{:shrinex, github: "heliohead/shrinex", tag: "v0.1.0"}]
end
```

## Scope (kept small on purpose)

In the library:

- `Shrinex.UploadedFile`: Shrine's data format (`id`, `storage`, `metadata`, `derivatives`) as an Ecto embed. JSON written by Shrine loads unchanged.
- `Shrinex.Storage`: storage contract, with three adapters:
  - `FileSystem`: a local directory. It must be a persistent volume in production.
  - `S3`: DigitalOcean Spaces or S3, using Req `aws_sigv4`, private objects, presigned GET (Range-friendly), and `prefix` for sharing a bucket.
  - `Url`: read-only legacy host (e.g. files still served by an old Rails/Shrine app).
- `Shrinex.upload/4`, `promote/3` (cache → store, including derivatives), `url/3`, `derivative_url/4`, `download/3`, `delete/2`
- `Shrinex.Id`: id generation (`prefix--uuid.ext`) and traversal-safe validation
- `Shrinex.Signature`: magic-byte detection (jpeg/png/webp/pdf/mp3/wav/ogg/m4a/mp4). It detects the container type only and doesn't prove the file is valid.
- `Shrinex.Plug`: serves a `FileSystem` storage, validating ids first

Stays in each app: processing pipelines (ImageMagick variants, ffmpeg/ffprobe),
LiveView upload options/error messages, naming prefixes, per-app legacy adapters.

## Usage

```elixir
defmodule MyApp.Uploads do
  use Shrinex, otp_app: :my_app
end

# config/runtime.exs
config :my_app, MyApp.Uploads,
  storages: %{
    "cache" => {Shrinex.Storage.FileSystem, directory: "/app/var/uploads", url_prefix: "/uploads"},
    "store" => {Shrinex.Storage.S3,
      bucket: System.fetch_env!("SPACES_BUCKET"),
      region: System.get_env("SPACES_REGION", "nyc3"),
      prefix: System.fetch_env!("SPACES_PREFIX"),
      access_key_id: System.fetch_env!("AWS_ACCESS_KEY_ID"),
      secret_access_key: System.fetch_env!("AWS_SECRET_ACCESS_KEY")}
  }

# endpoint.ex
plug Shrinex.Plug, at: "/uploads", storage: {MyApp.Uploads, "cache"}

# in a LiveView consume_uploaded_entry callback
{:ok, file} = MyApp.Uploads.upload(path, "cache", prefix: "jingle", filename: entry.client_name)
{:ok, file} = MyApp.Uploads.promote(file)   # usually from an Oban job
MyApp.Uploads.url(file)
```

Tests: point the S3 storage at `req_options: [plug: {Req.Test, MyStub}]`.

## Known limits

- `Shrinex.Plug` uses `send_file` without Range support. Serve audio and video from S3 in production.
- `promote/3` copies via a temp file (download + upload). Fine for current sizes. Server-side copy can come later.

## License

MIT. See [LICENSE](LICENSE).
