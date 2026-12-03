defmodule AivPlantDoctor.Knowledge.ConditionSymptom do
  use Ecto.Schema
  import Ecto.Changeset

  schema "condition_symptoms" do
    field :evidence_status, Ecto.Enum, values: [:unverified, :verified], default: :unverified
    field :reviewed_by, :string
    field :reviewed_at, :utc_datetime

    belongs_to :condition, AivPlantDoctor.Knowledge.Condition
    belongs_to :symptom, AivPlantDoctor.Knowledge.Symptom
    belongs_to :source, AivPlantDoctor.Knowledge.Source

    timestamps(type: :utc_datetime)
  end

  def changeset(condition_symptom, attrs) do
    condition_symptom
    |> cast(attrs, [
      :condition_id,
      :symptom_id,
      :evidence_status,
      :source_id,
      :reviewed_by,
      :reviewed_at
    ])
    |> validate_required([:condition_id, :symptom_id, :evidence_status])
    |> validate_evidence_provenance()
    |> validate_length(:reviewed_by, min: 1)
    |> foreign_key_constraint(:condition_id)
    |> foreign_key_constraint(:symptom_id)
    |> foreign_key_constraint(:source_id)
    |> unique_constraint([:condition_id, :symptom_id])
    |> check_constraint(:evidence_status, name: :condition_symptoms_evidence_status_check)
    |> check_constraint(:evidence_status,
      name: :condition_symptoms_verified_provenance_check
    )
  end

  defp validate_evidence_provenance(changeset) do
    if get_field(changeset, :evidence_status) == :verified do
      validate_required(changeset, [:source_id, :reviewed_by, :reviewed_at])
    else
      changeset
    end
  end
end
