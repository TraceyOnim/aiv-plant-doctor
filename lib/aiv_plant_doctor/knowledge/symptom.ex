defmodule AivPlantDoctor.Knowledge.Symptom do
  use Ecto.Schema
  import Ecto.Changeset

  schema "symptoms" do
    field :name, :string
    field :description, :string

    has_many :condition_symptoms, AivPlantDoctor.Knowledge.ConditionSymptom

    timestamps(type: :utc_datetime)
  end

  def changeset(symptom, attrs) do
    symptom
    |> cast(attrs, [:name, :description])
    |> validate_required([:name, :description])
    |> validate_length(:name, min: 1)
    |> validate_length(:description, min: 1)
    |> unique_constraint(:name)
  end
end
