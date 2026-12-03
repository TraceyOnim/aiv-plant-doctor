defmodule AivPlantDoctor.Knowledge.CropAlias do
  use Ecto.Schema
  import Ecto.Changeset

  schema "crop_aliases" do
    field :alias_name, :string
    field :ambiguity_note, :string

    belongs_to :crop, AivPlantDoctor.Knowledge.Crop

    timestamps(type: :utc_datetime)
  end

  def changeset(crop_alias, attrs) do
    crop_alias
    |> cast(attrs, [:alias_name, :ambiguity_note, :crop_id])
    |> validate_required([:alias_name, :crop_id])
    |> validate_length(:alias_name, min: 1)
    |> foreign_key_constraint(:crop_id)
    |> unique_constraint([:crop_id, :alias_name])
  end
end
