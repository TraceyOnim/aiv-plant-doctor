defmodule AivPlantDoctor.Repo.Migrations.AddImageUploadAccessTokenHash do
  use Ecto.Migration

  def change do
    alter table(:image_uploads) do
      add :access_token_hash, :string, null: false
    end

    create constraint(:image_uploads, :image_uploads_access_token_hash_check,
             check: "length(access_token_hash) = 64"
           )
  end
end
