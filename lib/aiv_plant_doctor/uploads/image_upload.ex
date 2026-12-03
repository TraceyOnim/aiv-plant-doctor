defmodule AivPlantDoctor.Uploads.ImageUpload do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}

  schema "image_uploads" do
    field :storage_key, :string
    field :content_type, :string
    field :byte_size, :integer
    field :access_token_hash, :string
    field :consented_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  def changeset(image_upload, attrs) do
    image_upload
    |> cast(attrs, [:storage_key, :content_type, :byte_size, :access_token_hash, :consented_at])
    |> validate_required([
      :storage_key,
      :content_type,
      :byte_size,
      :access_token_hash,
      :consented_at
    ])
    |> validate_inclusion(:content_type, ["image/jpeg", "image/png"])
    |> validate_number(:byte_size, greater_than: 0, less_than_or_equal_to: 5_242_880)
    |> validate_format(:access_token_hash, ~r/\A[0-9a-f]{64}\z/)
    |> unique_constraint(:storage_key)
    |> check_constraint(:content_type, name: :image_uploads_content_type_check)
    |> check_constraint(:byte_size, name: :image_uploads_byte_size_check)
    |> check_constraint(:access_token_hash, name: :image_uploads_access_token_hash_check)
  end
end
