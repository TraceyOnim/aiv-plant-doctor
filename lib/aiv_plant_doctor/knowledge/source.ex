defmodule AivPlantDoctor.Knowledge.Source do
  use Ecto.Schema
  import Ecto.Changeset

  schema "knowledge_sources" do
    field :title, :string
    field :publisher, :string
    field :citation, :string
    field :url, :string
    field :status, Ecto.Enum, values: [:unverified, :trusted, :rejected], default: :unverified
    field :trusted_by, :string
    field :trusted_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  def changeset(source, attrs) do
    source
    |> cast(attrs, [:title, :publisher, :citation, :url, :status, :trusted_by, :trusted_at])
    |> validate_required([:title, :publisher, :citation, :status])
    |> validate_trusted_provenance()
    |> validate_length(:title, min: 1)
    |> validate_length(:publisher, min: 1)
    |> validate_length(:citation, min: 1)
    |> validate_length(:trusted_by, min: 1)
    |> check_constraint(:status, name: :knowledge_sources_status_check)
    |> check_constraint(:status, name: :knowledge_sources_trusted_provenance_check)
  end

  defp validate_trusted_provenance(changeset) do
    if get_field(changeset, :status) == :trusted do
      validate_required(changeset, [:trusted_by, :trusted_at])
    else
      changeset
    end
  end
end
