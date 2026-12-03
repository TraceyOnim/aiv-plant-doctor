defmodule AivPlantDoctor.Knowledge do
  @moduledoc """
  Stores reviewed crop-health knowledge while keeping symptoms, causes, and
  crop-specific support status distinct.
  """

  import Ecto.Changeset, only: [add_error: 3, get_field: 2]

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
