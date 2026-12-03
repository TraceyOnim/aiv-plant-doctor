defmodule AivPlantDoctor.Repo.Migrations.CreateAgronomicKnowledge do
  use Ecto.Migration

  def change do
    create table(:knowledge_sources) do
      add :title, :string, null: false
      add :publisher, :string, null: false
      add :citation, :text, null: false
      add :url, :string
      add :status, :string, null: false, default: "unverified"
      add :trusted_by, :string
      add :trusted_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create constraint(:knowledge_sources, :knowledge_sources_status_check,
             check: "status IN ('unverified', 'trusted', 'rejected')"
           )

    create constraint(:knowledge_sources, :knowledge_sources_trusted_provenance_check,
             check:
               "status <> 'trusted' OR (length(trim(title)) > 0 AND length(trim(publisher)) > 0 AND length(trim(citation)) > 0 AND trusted_by IS NOT NULL AND length(trim(trusted_by)) > 0 AND trusted_at IS NOT NULL)"
           )

    create table(:crops) do
      add :name, :string, null: false
      add :scientific_name, :string, null: false
      add :approval_status, :string, null: false, default: "proposed"
      add :source_id, references(:knowledge_sources, on_delete: :restrict)
      add :reviewed_by, :string
      add :reviewed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:crops, [:scientific_name])

    create constraint(:crops, :crops_approval_status_check,
             check: "approval_status IN ('proposed', 'approved', 'deferred')"
           )

    create constraint(:crops, :crops_approved_provenance_check,
             check:
               "approval_status <> 'approved' OR (source_id IS NOT NULL AND reviewed_by IS NOT NULL AND length(trim(reviewed_by)) > 0 AND reviewed_at IS NOT NULL)"
           )

    create table(:crop_aliases) do
      add :alias_name, :string, null: false
      add :ambiguity_note, :text
      add :crop_id, references(:crops, on_delete: :restrict), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:crop_aliases, [:crop_id, :alias_name])

    create table(:conditions) do
      add :name, :string, null: false
      add :kind, :string, null: false
      add :approval_status, :string, null: false, default: "proposed"
      add :source_id, references(:knowledge_sources, on_delete: :restrict)
      add :reviewed_by, :string
      add :reviewed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:conditions, [:name, :kind])

    create constraint(:conditions, :conditions_kind_check, check: "kind IN ('pest', 'disease')")

    create constraint(:conditions, :conditions_approval_status_check,
             check: "approval_status IN ('proposed', 'approved', 'deferred')"
           )

    create constraint(:conditions, :conditions_approved_provenance_check,
             check:
               "approval_status <> 'approved' OR (source_id IS NOT NULL AND reviewed_by IS NOT NULL AND length(trim(reviewed_by)) > 0 AND reviewed_at IS NOT NULL)"
           )

    create table(:symptoms) do
      add :name, :string, null: false
      add :description, :text, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:symptoms, [:name])

    create table(:crop_conditions) do
      add :crop_id, references(:crops, on_delete: :restrict), null: false
      add :condition_id, references(:conditions, on_delete: :restrict), null: false
      add :status, :string, null: false, default: "unreviewed"
      add :source_id, references(:knowledge_sources, on_delete: :restrict)
      add :reviewed_by, :string
      add :reviewed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:crop_conditions, [:crop_id, :condition_id])

    create constraint(:crop_conditions, :crop_conditions_status_check,
             check: "status IN ('unreviewed', 'supported', 'unsupported')"
           )

    create constraint(:crop_conditions, :crop_conditions_supported_provenance_check,
             check:
               "status <> 'supported' OR (source_id IS NOT NULL AND reviewed_by IS NOT NULL AND length(trim(reviewed_by)) > 0 AND reviewed_at IS NOT NULL)"
           )

    create table(:condition_symptoms) do
      add :condition_id, references(:conditions, on_delete: :restrict), null: false
      add :symptom_id, references(:symptoms, on_delete: :restrict), null: false
      add :evidence_status, :string, null: false, default: "unverified"
      add :source_id, references(:knowledge_sources, on_delete: :restrict)
      add :reviewed_by, :string
      add :reviewed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:condition_symptoms, [:condition_id, :symptom_id])

    create constraint(:condition_symptoms, :condition_symptoms_evidence_status_check,
             check: "evidence_status IN ('unverified', 'verified')"
           )

    create constraint(:condition_symptoms, :condition_symptoms_verified_provenance_check,
             check:
               "evidence_status <> 'verified' OR (source_id IS NOT NULL AND reviewed_by IS NOT NULL AND length(trim(reviewed_by)) > 0 AND reviewed_at IS NOT NULL)"
           )

    create table(:recommendations) do
      add :crop_condition_id, references(:crop_conditions, on_delete: :restrict), null: false
      add :kind, :string, null: false
      add :guidance, :text, null: false
      add :status, :string, null: false, default: "draft"
      add :source_id, references(:knowledge_sources, on_delete: :restrict)
      add :reviewed_by, :string
      add :reviewed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create constraint(:recommendations, :recommendations_kind_check,
             check: "kind IN ('prevention', 'management')"
           )

    create constraint(:recommendations, :recommendations_status_check,
             check: "status IN ('draft', 'published')"
           )

    create constraint(:recommendations, :recommendations_published_provenance_check,
             check:
               "status <> 'published' OR (source_id IS NOT NULL AND reviewed_by IS NOT NULL AND length(trim(reviewed_by)) > 0 AND reviewed_at IS NOT NULL)"
           )
  end
end
