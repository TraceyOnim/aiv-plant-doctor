defmodule AivPlantDoctor.Knowledge.Condition do
  use Ecto.Schema
  import Ecto.Changeset

  schema "conditions" do
    field :name, :string
    field :kind, Ecto.Enum, values: [:pest, :disease]

    field :approval_status, Ecto.Enum,
      values: [:proposed, :approved, :deferred],
      default: :proposed

    field :reviewed_by, :string
    field :reviewed_at, :utc_datetime

    belongs_to :source, AivPlantDoctor.Knowledge.Source
    has_many :crop_conditions, AivPlantDoctor.Knowledge.CropCondition
    has_many :condition_symptoms, AivPlantDoctor.Knowledge.ConditionSymptom

    timestamps(type: :utc_datetime)
  end

  def changeset(condition, attrs) do
    condition
    |> cast(attrs, [
      :name,
      :kind,
      :approval_status,
      :source_id,
      :reviewed_by,
      :reviewed_at
    ])
    |> validate_required([:name, :kind, :approval_status])
    |> validate_approval_provenance()
    |> validate_length(:name, min: 1)
    |> validate_length(:reviewed_by, min: 1)
    |> foreign_key_constraint(:source_id)
    |> unique_constraint([:name, :kind])
    |> check_constraint(:kind, name: :conditions_kind_check)
    |> check_constraint(:approval_status, name: :conditions_approval_status_check)
    |> check_constraint(:approval_status, name: :conditions_approved_provenance_check)
  end

  defp validate_approval_provenance(changeset) do
    if get_field(changeset, :approval_status) == :approved do
      validate_required(changeset, [:source_id, :reviewed_by, :reviewed_at])
    else
      changeset
    end
  end
end
