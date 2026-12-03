defmodule AivPlantDoctor.Knowledge do
  @moduledoc """
  Stores reviewed crop-health knowledge while keeping symptoms, causes, and
  crop-specific support status distinct.
  """

  import Ecto.Changeset, only: [add_error: 3, get_field: 2]
  import Ecto.Query

  alias AivPlantDoctor.Knowledge.{
    Condition,
    ConditionSymptom,
    Crop,
    CropAlias,
    CropCondition,
    Recommendation,
    Source,
    Symptom
  }

  alias AivPlantDoctor.Repo

  def create_source(attrs) do
    %Source{}
    |> Source.changeset(attrs)
    |> Repo.insert()
  end

  def create_crop(attrs) do
    changeset = Crop.changeset(%Crop{}, attrs)

    with {:ok, changeset} <- require_trusted_source(changeset, :approval_status, :approved) do
      Repo.insert(changeset)
    end
  end

  def create_crop_alias(attrs) do
    %CropAlias{}
    |> CropAlias.changeset(attrs)
    |> Repo.insert()
  end

  def create_condition(attrs) do
    changeset = Condition.changeset(%Condition{}, attrs)

    with {:ok, changeset} <-
           require_trusted_source(changeset, :approval_status, :approved) do
      Repo.insert(changeset)
    end
  end

  def create_symptom(attrs) do
    %Symptom{}
    |> Symptom.changeset(attrs)
    |> Repo.insert()
  end

  def create_crop_condition(attrs) do
    changeset = CropCondition.changeset(%CropCondition{}, attrs)

    with {:ok, changeset} <- require_approved_crop_and_condition(changeset),
         {:ok, changeset} <- require_trusted_source(changeset, :status, :supported) do
      Repo.insert(changeset)
    end
  end

  def create_condition_symptom(attrs) do
    changeset = ConditionSymptom.changeset(%ConditionSymptom{}, attrs)

    with {:ok, changeset} <- require_approved_condition(changeset),
         {:ok, changeset} <-
           require_trusted_source(changeset, :evidence_status, :verified) do
      Repo.insert(changeset)
    end
  end

  def create_recommendation(attrs) do
    changeset = Recommendation.changeset(%Recommendation{}, attrs)

    with {:ok, changeset} <- require_supported_crop_condition(changeset),
         {:ok, changeset} <- require_trusted_source(changeset, :status, :published) do
      Repo.insert(changeset)
    end
  end

  def search_knowledge(params) when is_map(params) do
    with {:ok, filters} <- normalize_search_params(params) do
      results =
        supported_knowledge_query()
        |> apply_search_filters(filters)
        |> Repo.all()
        |> Enum.map(&serialize_crop_condition/1)

      outcome =
        cond do
          results != [] -> :found
          map_size(filters) > 0 -> :uncertain
          true -> :no_results
        end

      {:ok, %{outcome: outcome, results: results}}
    end
  end

  def search_knowledge(_params), do: {:error, :invalid_params}

  defp normalize_search_params(params) do
    Enum.reduce_while(
      [{"query", :query}, {"crop", :crop}, {"condition", :condition}],
      {:ok, %{}},
      fn {key, field}, {:ok, filters} ->
        case Map.get(params, key, Map.get(params, String.to_existing_atom(key))) do
          nil ->
            {:cont, {:ok, filters}}

          value when is_binary(value) ->
            value = String.trim(value)

            cond do
              value == "" ->
                {:cont, {:ok, filters}}

              String.length(value) > 120 ->
                {:halt, {:error, :invalid_params}}

              true ->
                {:cont, {:ok, Map.put(filters, field, value)}}
            end

          _ ->
            {:halt, {:error, :invalid_params}}
        end
      end
    )
    |> case do
      {:ok, filters} ->
        normalize_kind(params, filters)

      error ->
        error
    end
  end

  defp normalize_kind(params, filters) do
    case Map.get(params, "kind", Map.get(params, :kind)) do
      nil ->
        {:ok, filters}

      kind when kind in ["pest", "disease", :pest, :disease] ->
        {:ok, Map.put(filters, :kind, to_string(kind))}

      _ ->
        {:error, :invalid_params}
    end
  end

  defp supported_knowledge_query do
    recommendation_query =
      from recommendation in Recommendation,
        join: recommendation_source in assoc(recommendation, :source),
        where: recommendation.status == :published,
        where: recommendation_source.status == :trusted,
        preload: [source: recommendation_source]

    condition_symptom_query =
      from condition_symptom in ConditionSymptom,
        join: symptom_source in assoc(condition_symptom, :source),
        where: condition_symptom.evidence_status == :verified,
        where: symptom_source.status == :trusted,
        preload: [:symptom, source: symptom_source]

    from crop_condition in CropCondition,
      as: :crop_condition,
      join: crop in assoc(crop_condition, :crop),
      as: :crop,
      join: crop_source in assoc(crop, :source),
      join: condition in assoc(crop_condition, :condition),
      as: :condition,
      join: condition_source in assoc(condition, :source),
      join: support_source in assoc(crop_condition, :source),
      where: crop_condition.status == :supported,
      where: crop.approval_status == :approved,
      where: crop_source.status == :trusted,
      where: condition.approval_status == :approved,
      where: condition_source.status == :trusted,
      where: support_source.status == :trusted,
      preload: [
        crop: [:aliases, :source],
        condition: [:source, condition_symptoms: ^condition_symptom_query],
        source: [],
        recommendations: ^recommendation_query
      ]
  end

  defp apply_search_filters(query, filters) do
    Enum.reduce(filters, query, fn
      {:query, value}, query ->
        pattern = search_pattern(value)

        where(
          query,
          [crop: crop, condition: condition],
          ilike(crop.name, ^pattern) or
            ilike(crop.scientific_name, ^pattern) or
            ilike(condition.name, ^pattern) or
            exists(
              from crop_alias in CropAlias,
                where: crop_alias.crop_id == parent_as(:crop).id,
                where: ilike(crop_alias.alias_name, ^pattern)
            ) or
            exists(
              from condition_symptom in ConditionSymptom,
                join: symptom in assoc(condition_symptom, :symptom),
                join: source in assoc(condition_symptom, :source),
                where: condition_symptom.condition_id == parent_as(:condition).id,
                where: condition_symptom.evidence_status == :verified,
                where: source.status == :trusted,
                where: ilike(symptom.name, ^pattern) or ilike(symptom.description, ^pattern)
            ) or
            exists(
              from recommendation in Recommendation,
                join: source in assoc(recommendation, :source),
                where: recommendation.crop_condition_id == parent_as(:crop_condition).id,
                where: recommendation.status == :published,
                where: source.status == :trusted,
                where: ilike(recommendation.guidance, ^pattern)
            )
        )

      {:crop, value}, query ->
        pattern = search_pattern(value)

        where(
          query,
          [crop: crop],
          ilike(crop.name, ^pattern) or
            ilike(crop.scientific_name, ^pattern) or
            exists(
              from crop_alias in CropAlias,
                where: crop_alias.crop_id == parent_as(:crop).id,
                where: ilike(crop_alias.alias_name, ^pattern)
            )
        )

      {:condition, value}, query ->
        pattern = search_pattern(value)
        where(query, [condition: condition], ilike(condition.name, ^pattern))

      {:kind, value}, query ->
        where(query, [condition: condition], condition.kind == ^String.to_existing_atom(value))
    end)
  end

  defp search_pattern(value) do
    escaped =
      value
      |> String.replace("\\", "\\\\")
      |> String.replace("%", "\\%")
      |> String.replace("_", "\\_")

    "%#{escaped}%"
  end

  defp serialize_crop_condition(crop_condition) do
    %{
      status: "supported",
      review: review_provenance(crop_condition),
      crop: %{
        name: crop_condition.crop.name,
        scientific_name: crop_condition.crop.scientific_name,
        approval_status: "approved",
        aliases:
          Enum.map(crop_condition.crop.aliases, fn crop_alias ->
            %{name: crop_alias.alias_name, ambiguity_note: crop_alias.ambiguity_note}
          end),
        review: review_provenance(crop_condition.crop),
        source: serialize_source(crop_condition.crop.source)
      },
      condition: %{
        name: crop_condition.condition.name,
        kind: Atom.to_string(crop_condition.condition.kind),
        approval_status: "approved",
        review: review_provenance(crop_condition.condition),
        source: serialize_source(crop_condition.condition.source)
      },
      symptoms:
        Enum.map(crop_condition.condition.condition_symptoms, fn association ->
          %{
            name: association.symptom.name,
            description: association.symptom.description,
            evidence_status: Atom.to_string(association.evidence_status),
            review: review_provenance(association),
            source: serialize_source(association.source)
          }
        end),
      recommendations:
        Enum.map(crop_condition.recommendations, fn recommendation ->
          %{
            kind: Atom.to_string(recommendation.kind),
            guidance: recommendation.guidance,
            status: Atom.to_string(recommendation.status),
            review: review_provenance(recommendation),
            source: serialize_source(recommendation.source)
          }
        end)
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
      status: Atom.to_string(source.status),
      trusted_by: source.trusted_by,
      trusted_at: source.trusted_at
    }
  end

  defp require_trusted_source(changeset, status_field, required_status) do
    if get_field(changeset, status_field) == required_status do
      case fetch_record(Source, get_field(changeset, :source_id)) do
        %Source{status: :trusted} ->
          {:ok, changeset}

        _ ->
          {:error, add_error(changeset, :source_id, "must reference a trusted source")}
      end
    else
      {:ok, changeset}
    end
  end

  defp require_approved_crop_and_condition(changeset) do
    if get_field(changeset, :status) == :supported do
      crop = fetch_record(Crop, get_field(changeset, :crop_id))
      condition = fetch_record(Condition, get_field(changeset, :condition_id))

      if match?(%Crop{approval_status: :approved}, crop) and
           match?(%Condition{approval_status: :approved}, condition) do
        {:ok, changeset}
      else
        {:error,
         changeset
         |> add_error(:crop_id, "and condition must both be approved before support is published")
         |> add_error(:condition_id, "and crop must both be approved before support is published")}
      end
    else
      {:ok, changeset}
    end
  end

  defp require_approved_condition(changeset) do
    if get_field(changeset, :evidence_status) == :verified do
      case fetch_record(Condition, get_field(changeset, :condition_id)) do
        %Condition{approval_status: :approved} ->
          {:ok, changeset}

        _ ->
          {:error, add_error(changeset, :condition_id, "must reference an approved condition")}
      end
    else
      {:ok, changeset}
    end
  end

  defp require_supported_crop_condition(changeset) do
    if get_field(changeset, :status) == :published do
      case fetch_record(CropCondition, get_field(changeset, :crop_condition_id)) do
        %CropCondition{status: :supported, crop_id: crop_id, condition_id: condition_id} ->
          crop = fetch_record(Crop, crop_id)
          condition = fetch_record(Condition, condition_id)

          if match?(%Crop{approval_status: :approved}, crop) and
               match?(%Condition{approval_status: :approved}, condition) do
            {:ok, changeset}
          else
            {:error,
             add_error(
               changeset,
               :crop_condition_id,
               "must reference an approved crop and condition"
             )}
          end

        _ ->
          {:error,
           add_error(changeset, :crop_condition_id, "must reference a supported crop condition")}
      end
    else
      {:ok, changeset}
    end
  end

  defp fetch_record(_schema, nil), do: nil
  defp fetch_record(schema, id), do: Repo.get(schema, id)
end
