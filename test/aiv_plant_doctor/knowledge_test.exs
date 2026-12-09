defmodule AivPlantDoctor.KnowledgeTest do
  use AivPlantDoctor.DataCase, async: true

  import Ecto.Query

  alias AivPlantDoctor.Knowledge
  alias AivPlantDoctor.KnowledgeSeeds
  alias AivPlantDoctor.Knowledge.Source
  alias AivPlantDoctor.Repo

  @reviewed_at ~U[2026-12-03 00:00:00Z]

  describe "V1 seed data" do
    test "imports approved crops and leaves candidate conditions deferred" do
      assert :ok = KnowledgeSeeds.seed()
      assert :ok = KnowledgeSeeds.seed()

      approved_crops =
        Repo.all(
          from crop in AivPlantDoctor.Knowledge.Crop,
            where: crop.approval_status == :approved
        )

      assert length(approved_crops) == 7
      assert Enum.all?(approved_crops, &(&1.source_id != nil))

      deferred_conditions =
        Repo.all(
          from condition in AivPlantDoctor.Knowledge.Condition,
            where: condition.approval_status == :deferred
        )

      assert length(deferred_conditions) == 16

      aliases =
        Repo.all(
          from alias in AivPlantDoctor.Knowledge.CropAlias,
            where: alias.crop_id in ^Enum.map(approved_crops, & &1.id)
        )

      assert length(aliases) == 14

      assert {:ok, %{outcome: :uncertain, results: []}} =
               Knowledge.search_knowledge(%{"condition" => "Aphids"})
    end
  end

  describe "knowledge provenance" do
    test "trusted sources require reviewer and review date" do
      changeset =
        Source.changeset(%Source{}, %{
          title: "Reference",
          publisher: "Agricultural research institute",
          citation: "Reference citation",
          status: :trusted
        })

      refute changeset.valid?
      assert %{trusted_by: [_], trusted_at: [_]} = errors_on(changeset)
    end

    test "approved crops and conditions require trusted sources" do
      assert {:error, missing_source_changeset} =
               Knowledge.create_crop(%{
                 name: "Missing source crop",
                 scientific_name: "Missing source plant",
                 approval_status: :approved,
                 reviewed_by: "Agronomist",
                 reviewed_at: @reviewed_at
               })

      assert "must reference a trusted source" in errors_on(missing_source_changeset).source_id

      assert {:ok, source} =
               Knowledge.create_source(%{
                 title: "Unreviewed source",
                 publisher: "Agricultural research institute",
                 citation: "Reference citation"
               })

      crop_attrs = %{
        name: "Example crop",
        scientific_name: "Example plant",
        approval_status: :approved,
        source_id: source.id,
        reviewed_by: "Agronomist",
        reviewed_at: @reviewed_at
      }

      assert {:error, crop_changeset} = Knowledge.create_crop(crop_attrs)
      assert "must reference a trusted source" in errors_on(crop_changeset).source_id

      assert {:error, condition_changeset} =
               Knowledge.create_condition(%{
                 name: "Example pest",
                 kind: :pest,
                 approval_status: :approved,
                 source_id: source.id,
                 reviewed_by: "Agronomist",
                 reviewed_at: @reviewed_at
               })

      assert "must reference a trusted source" in errors_on(condition_changeset).source_id
    end
  end

  describe "crop-specific support and recommendations" do
    test "published recommendations require supported approved crop-condition knowledge" do
      source = trusted_source()
      crop = approved_crop(source)
      condition = approved_condition(source)

      assert {:ok, crop_condition} =
               Knowledge.create_crop_condition(%{
                 crop_id: crop.id,
                 condition_id: condition.id,
                 status: :supported,
                 source_id: source.id,
                 reviewed_by: "Agronomist",
                 reviewed_at: @reviewed_at
               })

      assert {:ok, recommendation} =
               Knowledge.create_recommendation(%{
                 crop_condition_id: crop_condition.id,
                 kind: :prevention,
                 guidance: "Expert-reviewed prevention guidance.",
                 status: :published,
                 source_id: source.id,
                 reviewed_by: "Agronomist",
                 reviewed_at: @reviewed_at
               })

      assert recommendation.status == :published
      assert recommendation.crop_condition_id == crop_condition.id
    end

    test "unreviewed and unsupported crop-condition links cannot publish recommendations" do
      source = trusted_source()
      crop = approved_crop(source)

      for {status, suffix} <- [{:unreviewed, "uncertain"}, {:unsupported, "unsupported"}] do
        condition = approved_condition(source, suffix)

        assert {:ok, crop_condition} =
                 Knowledge.create_crop_condition(%{
                   crop_id: crop.id,
                   condition_id: condition.id,
                   status: status
                 })

        assert {:error, changeset} =
                 Knowledge.create_recommendation(%{
                   crop_condition_id: crop_condition.id,
                   kind: :management,
                   guidance: "Guidance that must remain unpublished.",
                   status: :published,
                   source_id: source.id,
                   reviewed_by: "Agronomist",
                   reviewed_at: @reviewed_at
                 })

        assert "must reference a supported crop condition" in errors_on(changeset).crop_condition_id
      end
    end

    test "supported classes cannot be approved before both crop and condition" do
      source = trusted_source()

      assert {:ok, crop} =
               Knowledge.create_crop(%{
                 name: "Proposed crop",
                 scientific_name: "Proposed plant",
                 source_id: source.id
               })

      assert {:ok, condition} =
               Knowledge.create_condition(%{
                 name: "Proposed condition",
                 kind: :disease,
                 source_id: source.id
               })

      assert {:error, changeset} =
               Knowledge.create_crop_condition(%{
                 crop_id: crop.id,
                 condition_id: condition.id,
                 status: :supported,
                 source_id: source.id,
                 reviewed_by: "Agronomist",
                 reviewed_at: @reviewed_at
               })

      assert "and condition must both be approved before support is published" in errors_on(
               changeset
             ).crop_id
    end
  end

  describe "symptoms and conditions" do
    test "verified symptoms are explicitly linked without being treated as confirmed diagnoses" do
      source = trusted_source()
      condition = approved_condition(source)

      assert {:ok, symptom} =
               Knowledge.create_symptom(%{
                 name: "Leaf spots",
                 description: "Visible spots on leaves."
               })

      assert {:ok, association} =
               Knowledge.create_condition_symptom(%{
                 condition_id: condition.id,
                 symptom_id: symptom.id,
                 evidence_status: :verified,
                 source_id: source.id,
                 reviewed_by: "Agronomist",
                 reviewed_at: @reviewed_at
               })

      assert association.evidence_status == :verified
      assert association.condition_id == condition.id
      assert association.symptom_id == symptom.id
      refute Map.has_key?(symptom, :condition_id)
    end
  end

  defp trusted_source do
    assert {:ok, source} =
             Knowledge.create_source(%{
               title: "Reviewed agricultural reference",
               publisher: "Agricultural research institute",
               citation: "Verified reference for test",
               status: :trusted,
               trusted_by: "Agronomist",
               trusted_at: @reviewed_at
             })

    source
  end

  defp approved_crop(source) do
    assert {:ok, crop} =
             Knowledge.create_crop(%{
               name: "Example crop",
               scientific_name: "Example plant",
               approval_status: :approved,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    crop
  end

  defp approved_condition(source, name \\ "Example condition") do
    assert {:ok, condition} =
             Knowledge.create_condition(%{
               name: name,
               kind: :pest,
               approval_status: :approved,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    condition
  end
end
