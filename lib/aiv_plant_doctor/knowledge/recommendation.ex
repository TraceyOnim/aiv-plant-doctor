defmodule AivPlantDoctor.Knowledge.Recommendation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "recommendations" do
    field :kind, Ecto.Enum, values: [:prevention, :management]
    field :guidance, :string
    field :status, Ecto.Enum, values: [:draft, :published], default: :draft
    field :reviewed_by, :string
    field :reviewed_at, :utc_datetime

    belongs_to :crop_condition, AivPlantDoctor.Knowledge.CropCondition
    belongs_to :source, AivPlantDoctor.Knowledge.Source

    timestamps(type: :utc_datetime)
  end

  def changeset(recommendation, attrs) do
    recommendation
    |> cast(attrs, [
      :crop_condition_id,
      :kind,
      :guidance,
      :status,
      :source_id,
      :reviewed_by,
      :reviewed_at
    ])
    |> validate_required([:crop_condition_id, :kind, :guidance, :status])
    |> validate_publication_provenance()
    |> validate_length(:guidance, min: 1)
    |> validate_length(:reviewed_by, min: 1)
    |> foreign_key_constraint(:crop_condition_id)
    |> foreign_key_constraint(:source_id)
    |> check_constraint(:kind, name: :recommendations_kind_check)
    |> check_constraint(:status, name: :recommendations_status_check)
    |> check_constraint(:status, name: :recommendations_published_provenance_check)
  end

  defp validate_publication_provenance(changeset) do
    if get_field(changeset, :status) == :published do
      validate_required(changeset, [:source_id, :reviewed_by, :reviewed_at])
    else
      changeset
    end
  end
end
