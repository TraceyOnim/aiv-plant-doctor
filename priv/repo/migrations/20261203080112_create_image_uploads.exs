defmodule AivPlantDoctor.Repo.Migrations.CreateImageUploads do
  use Ecto.Migration

  def change do
    create table(:image_uploads, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :storage_key, :string, null: false
      add :content_type, :string, null: false
      add :byte_size, :integer, null: false
      add :consented_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:image_uploads, [:storage_key])

    create constraint(:image_uploads, :image_uploads_content_type_check,
             check: "content_type IN ('image/jpeg', 'image/png')"
           )

    create constraint(:image_uploads, :image_uploads_byte_size_check,
             check: "byte_size > 0 AND byte_size <= 5242880"
           )
  end
end
