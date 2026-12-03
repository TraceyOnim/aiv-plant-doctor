defmodule AivPlantDoctor.Knowledge.CropCondition do
  use Ecto.Schema
  import Ecto.Changeset

  schema "crop_conditions" do
    field :status, Ecto.Enum,
      values: [:unreviewed, :supported, :unsupported],
      default: :unreviewed

    field :reviewed_by, :string
    field :reviewed_at, :utc_datetime

    belongs_to :crop, AivPlantDoctor.Knowledge.Crop
    belongs_to :condition, AivPlantDoctor.Knowledge.Condition
    belongs_to :source, AivPlantDoctor.Knowledge.Source
    has_many :recommendations, AivPlantDoctor.Knowledge.Recommendation

    timestamps(type: :utc_datetime)
  end

  def changeset(crop_condition, attrs) do
    crop_condition
    |> cast(attrs, [:crop_id, :condition_id, :status, :source_id, :reviewed_by, :reviewed_at])
    |> validate_required([:crop_id, :condition_id, :status])
    |> validate_support_provenance()
    |> validate_length(:reviewed_by, min: 1)
    |> foreign_key_constraint(:crop_id)
    |> foreign_key_constraint(:condition_id)
    |> foreign_key_constraint(:source_id)
    |> unique_constraint([:crop_id, :condition_id])
    |> check_constraint(:status, name: :crop_conditions_status_check)
    |> check_constraint(:status, name: :crop_conditions_supported_provenance_check)
  end

  defp validate_support_provenance(changeset) do
    if get_field(changeset, :status) == :supported do
      validate_required(changeset, [:source_id, :reviewed_by, :reviewed_at])
    else
      changeset
    end
  end
end
