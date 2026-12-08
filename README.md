# UploadKit

Shrine-style uploads for Phoenix. Extracted from the upload code in `sorteto` and
`new_izak` (itself a port of [Shrine](https://github.com/shrinerb/shrine)).

## Scope (kept small on purpose)

In the library:

- `UploadKit.UploadedFile`: Shrine's data format (`id`, `storage`, `metadata`, `derivatives`) as an Ecto embed. Existing Shrine/izak/sorteto JSON loads unchanged.
- `UploadKit.Storage`: storage contract, with three adapters:
  - `FileSystem`: a local directory. It must be a persistent volume in production.
  - `S3`: DigitalOcean Spaces or S3, using Req `aws_sigv4`, private objects, presigned GET (Range-friendly), and `prefix` for sharing a bucket.
  - `Url`: read-only legacy host (e.g. izak `"cache"`).
- `UploadKit.upload/4`, `promote/3` (cache → store, including derivatives), `url/3`, `derivative_url/4`, `download/3`, `delete/2`
- `UploadKit.Id`: id generation (`prefix--uuid.ext`) and traversal-safe validation
- `UploadKit.Signature`: magic-byte detection (jpeg/png/webp/pdf/mp3/wav/ogg/m4a/mp4). It detects the container type only and doesn't prove the file is valid.
- `UploadKit.Plug`: serves a `FileSystem` storage, validating ids first

Stays in each app: processing pipelines (ImageMagick variants, ffmpeg/ffprobe),
LiveView upload options/error messages, naming prefixes, per-app legacy adapters.

## Usage

```elixir
defmodule MyApp.Uploads do
  use UploadKit, otp_app: :my_app
end

# config/runtime.exs
config :my_app, MyApp.Uploads,
  storages: %{
    "cache" => {UploadKit.Storage.FileSystem, directory: "/app/var/uploads", url_prefix: "/uploads"},
    "store" => {UploadKit.Storage.S3,
      bucket: System.fetch_env!("SPACES_BUCKET"),
      region: System.get_env("SPACES_REGION", "nyc3"),
      prefix: System.fetch_env!("SPACES_PREFIX"),
      access_key_id: System.fetch_env!("AWS_ACCESS_KEY_ID"),
      secret_access_key: System.fetch_env!("AWS_SECRET_ACCESS_KEY")}
  }

# endpoint.ex
plug UploadKit.Plug, at: "/uploads", storage: {MyApp.Uploads, "cache"}

# in a LiveView consume_uploaded_entry callback
{:ok, file} = MyApp.Uploads.upload(path, "cache", prefix: "jingle", filename: entry.client_name)
{:ok, file} = MyApp.Uploads.promote(file)   # usually from an Oban job
MyApp.Uploads.url(file)
```

Tests: point the S3 storage at `req_options: [plug: {Req.Test, MyStub}]`.

## Adoption order

1. `som_da_loja_ex`: first consumer (audio).
2. `sorteto`: replace `Sorteto.UploadStorage` + `UploadData`. Keep image/video pipelines.
3. `new_izak`: replace `Izak.Uploader` storage parts. Map legacy `"cache"` to `Storage.Url` and keep the `uploads.location` enum in an app-level adapter.

## Known limits

- `UploadKit.Plug` uses `send_file` without Range support. Serve audio and video from S3 in production.
- `promote/3` copies via a temp file (download + upload). Fine for current sizes. Server-side copy can come later.
