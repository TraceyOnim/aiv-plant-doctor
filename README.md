# AIV Plant Doctor

AI-powered pest and disease identification for African Indigenous Vegetable farmers.

## Overview
AIV Plant Doctor is a mobile-friendly agricultural decision-support platform that helps farmers identify pests and diseases affecting African Indigenous Vegetables, understand the damage they cause, and access expert-reviewed organic management guidance.

## Goals
- Identify common AIV pests and diseases from uploaded images
- Surface confidence and uncertainty clearly
- Link diagnoses to crop-specific, expert-reviewed recommendations
- Support sustainable and organic management decisions

## Tech stack
- Phoenix LiveView
- PostgreSQL
- Oban
- Python / FastAPI
- PyTorch
- Docker

## Agronomic knowledge model

Knowledge records distinguish crop identities and aliases, pest or disease
conditions, observable symptoms, and crop-specific prevention or management
recommendations. Support and evidence links remain explicit; symptoms are not
stored as diagnoses. Records can be approved, verified, supported, or published
only with a trusted source and reviewer provenance. No unreviewed catalog data
is seeded by the schema.

The JSON endpoint `GET /api/knowledge/search` accepts optional `query`, `crop`,
`condition`, and `kind` (`pest` or `disease`) filters. Results include only
supported crop-condition links and verified symptoms, with published
recommendations and their source/review provenance. A filtered query with no
reviewed match returns `outcome: "uncertain"` and no recommendations; this is
not a diagnosis.

## Image upload and storage

`POST /api/uploads` accepts multipart fields `image` and `consent=true`.
Only structurally validated JPEG and PNG images up to 5 MB are accepted; the
stored content type is determined from the file bytes, not its submitted name
or content type. The response includes an opaque upload ID and one-time bearer
token; retrieve the image with `GET /api/uploads/:id` and the
`X-Upload-Token` header. The token is returned only at upload time and only its
hash is persisted. Upload metadata excludes the original filename and records
only storage key, content type, size, consent time, and token hash.

Development and tests use a private local adapter under the system temporary
directory (override with `UPLOADS_DIR` or `UPLOADS_DIR_TEST`). Production has
no default image-storage adapter: configure a private S3-compatible adapter
implementing `AivPlantDoctor.Uploads.Storage` before enabling uploads. Obtain
the farmer's informed consent before upload, keep image bytes and storage keys
and bearer tokens out of logs, and enforce case-level authorization around
retrieval before deploying these endpoints to farmers.

## Status
Proposed / development planning

## Contributor guidance
- Start with one GitHub issue and submit a focused pull request for that task.
- Project-wide behavior and safety rules are in `.github/copilot-instructions.md`.
- Elixir and agronomic-data rules are in `.github/instructions/`.
- Use the `aiv-knowledge-base` skill when working on agricultural knowledge or recommendations.

## Local development

Prerequisites:
- Elixir 1.17 or later
- PostgreSQL 14 or later

Install dependencies and create, migrate, and seed the development database:

```sh
mix setup
```

`mix setup` installs Hex dependencies and frontend tooling, then prepares PostgreSQL.
The development and test database settings use `PGUSER`, `PGPASSWORD`, `PGHOST`, and
`PGDATABASE`/`PGDATABASE_TEST` environment variables when they are set.

Start the application:

```sh
mix phx.server
```

Then open `http://localhost:4000`.

Reset and recreate the development database:

```sh
mix ecto.reset
```

Run the formatter and test suite:

```sh
mix format --check-formatted
mix test
```
