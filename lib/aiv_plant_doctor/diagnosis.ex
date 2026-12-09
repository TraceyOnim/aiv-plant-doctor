defmodule AivPlantDoctor.Diagnosis do
  @moduledoc """
  Processes deterministic mock diagnosis responses without confirming
  unsupported or uncertain agronomic outcomes.
  """

  import Ecto.Query

  alias AivPlantDoctor.Knowledge.CropCondition
  alias AivPlantDoctor.{Repo, Uploads}

  @scenarios [:supported, :uncertain, :unsupported, :insufficient_evidence]
  def diagnose(params) when is_map(params) do
    with {:ok, image_id} <- required_string(params, "image_id"),
         {:ok, access_token} <- required_string(params, "access_token"),
         {:ok, crop_name} <- required_string(params, "crop"),
         {:ok, scenario} <- required_scenario(params),
         {:ok, _image_upload, _contents} <- Uploads.get_image(image_id, access_token) do
      process_mock_response(crop_name, scenario)
    end
  end

  def diagnose(_params), do: {:error, :invalid_request}

  defp required_string(params, key) do
    case Map.get(params, key) do
      value when is_binary(value) ->
        value = String.trim(value)
        if value != "", do: {:ok, value}, else: {:error, :invalid_request}

      _ ->
        {:error, :invalid_request}
    end
  end

  defp required_scenario(params) do
    case Map.get(params, "scenario", "uncertain") do
      value when is_binary(value) ->
        case Enum.find(@scenarios, &(Atom.to_string(&1) == value)) do
          nil -> {:error, :invalid_scenario}
          scenario -> {:ok, scenario}
        end

      value when value in @scenarios ->
        {:ok, value}

      _ ->
        {:error, :invalid_scenario}
    end
  end

  defp process_mock_response(crop_name, :supported) do
    crop_condition =
      Repo.one(
        from cc in CropCondition,
          join: crop in assoc(cc, :crop),
          as: :crop,
          join: condition in assoc(cc, :condition),
          as: :condition,
          join: cc_source in assoc(cc, :source),
          join: crop_source in assoc(crop, :source),
          join: condition_source in assoc(condition, :source),
          where: cc.status == :supported,
          where: crop.approval_status == :approved,
          where: condition.approval_status == :approved,
          where: cc_source.status == :trusted,
          where: crop_source.status == :trusted,
          where: condition_source.status == :trusted,
          where:
            ilike(crop.name, ^crop_name) or
              ilike(crop.scientific_name, ^crop_name) or
              exists(
                from alias in AivPlantDoctor.Knowledge.CropAlias,
                  where: alias.crop_id == parent_as(:crop).id,
                  where: ilike(alias.alias_name, ^crop_name)
              ),
          preload: [
            crop: [:aliases, :source],
            condition: [:source],
            source: [],
            recommendations: :source
          ],
          limit: 1
      )

    if crop_condition do
      supported_result(crop_condition)
    else
      {:ok, uncertain_result(crop_name)}
    end
  end

  defp process_mock_response(crop_name, :uncertain),
    do: {:ok, uncertain_result(crop_name)}

  defp process_mock_response(crop_name, :unsupported),
    do: {:ok, unsupported_result(crop_name)}

  defp process_mock_response(crop_name, :insufficient_evidence),
    do: {:ok, insufficient_evidence_result(crop_name)}

  defp supported_result(crop_condition) do
    recommendations =
      crop_condition.recommendations
      |> Enum.filter(&(&1.status == :published and &1.source.status == :trusted))
      |> Enum.map(fn recommendation ->
        %{
          kind: Atom.to_string(recommendation.kind),
          guidance: recommendation.guidance,
          review: review_provenance(recommendation),
          source: serialize_source(recommendation.source)
        }
      end)

    {:ok,
     %{
       outcome: "supported",
       crop: crop_condition.crop.name,
       possible_class: %{
         name: crop_condition.condition.name,
         kind: Atom.to_string(crop_condition.condition.kind),
         confirmed: false
       },
       evidence: [
         %{
           type: "observable_symptom",
           description:
             "The mock inference supplied a symptom consistent with the approved class.",
           status: "mock"
         }
       ],
       uncertainty: "low",
       severity: "unknown",
       recommendations: recommendations,
       escalation_required: false,
       additional_photos_requested: false,
       review: review_provenance(crop_condition)
     }}
  end

  defp uncertain_result(crop_name) do
    %{
      outcome: "uncertain",
      crop: crop_name,
      possible_class: nil,
      evidence: [],
      uncertainty: "high",
      severity: "unknown",
      recommendations: [],
      escalation_required: false,
      additional_photos_requested: true,
      guidance:
        "The evidence is insufficient for a confirmed diagnosis. Capture clearer images of the affected area and the underside of leaves."
    }
  end

  defp unsupported_result(crop_name) do
    %{
      outcome: "unsupported",
      crop: crop_name,
      possible_class: nil,
      evidence: [],
      uncertainty: "unknown",
      severity: "unknown",
      recommendations: [],
      escalation_required: true,
      additional_photos_requested: true,
      guidance:
        "This crop or condition is outside the approved V1 support. Refer the unresolved case to an extension officer."
    }
  end

  defp insufficient_evidence_result(crop_name) do
    %{
      outcome: "insufficient_evidence",
      crop: crop_name,
      possible_class: nil,
      evidence: [],
      uncertainty: "unknown",
      severity: "unknown",
      recommendations: [],
      escalation_required: false,
      additional_photos_requested: true,
      guidance:
        "The image does not provide enough evidence for a diagnosis. Capture close-up and whole-plant images, including stems and roots where relevant."
    }
  end

  defp review_provenance(record) do
    %{
      reviewed_by: record.reviewed_by,
      reviewed_at: record.reviewed_at
    }
  end

  defp serialize_source(source) do
    %{
      title: source.title,
      publisher: source.publisher,
      citation: source.citation,
      url: source.url,
      status: Atom.to_string(source.status)
    }
  end
end
