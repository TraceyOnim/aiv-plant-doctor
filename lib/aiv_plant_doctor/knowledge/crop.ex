defmodule AivPlantDoctor.Knowledge.Crop do
  use Ecto.Schema
  import Ecto.Changeset

  schema "crops" do
    field :name, :string
    field :scientific_name, :string

    field :approval_status, Ecto.Enum,
      values: [:proposed, :approved, :deferred],
      default: :proposed

    field :reviewed_by, :string
    field :reviewed_at, :utc_datetime

    belongs_to :source, AivPlantDoctor.Knowledge.Source
    has_many :aliases, AivPlantDoctor.Knowledge.CropAlias
    has_many :crop_conditions, AivPlantDoctor.Knowledge.CropCondition

    timestamps(type: :utc_datetime)
  end

  def changeset(crop, attrs) do
    crop
    |> cast(attrs, [
      :name,
      :scientific_name,
      :approval_status,
      :source_id,
      :reviewed_by,
      :reviewed_at
    ])
    |> validate_required([:name, :scientific_name, :approval_status])
    |> validate_approval_provenance()
    |> validate_length(:name, min: 1)
    |> validate_length(:scientific_name, min: 1)
    |> validate_length(:reviewed_by, min: 1)
    |> foreign_key_constraint(:source_id)
    |> unique_constraint(:scientific_name)
    |> check_constraint(:approval_status, name: :crops_approval_status_check)
    |> check_constraint(:approval_status, name: :crops_approved_provenance_check)
  end

  defp validate_approval_provenance(changeset) do
    if get_field(changeset, :approval_status) == :approved do
      validate_required(changeset, [:source_id, :reviewed_by, :reviewed_at])
    else
      changeset
    end
  end
end
