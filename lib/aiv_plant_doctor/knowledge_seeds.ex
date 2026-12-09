defmodule AivPlantDoctor.KnowledgeSeeds do
  @moduledoc false

  alias AivPlantDoctor.Knowledge
  alias AivPlantDoctor.Knowledge.{CropAlias, Source}
  alias AivPlantDoctor.Repo

  import Ecto.Query

  @reviewed_at ~U[2026-11-19 19:05:15Z]

  @crops [
    %{
      name: "African nightshade",
      scientific_name: "Solanum scabrum",
      aliases: [
        {"Managu", "Local name used in Kenya"},
        {"African nightshade", nil}
      ]
    },
    %{
      name: "Amaranth",
      scientific_name: "Amaranthus species",
      aliases: [
        {"Terere", "Local name used in Kenya"},
        {"Amaranth", nil}
      ]
    },
    %{
      name: "Spider plant",
      scientific_name: "Cleome gynandra",
      aliases: [
        {"Saga", "Local name used in Kenya"},
        {"Spider plant", nil}
      ]
    },
    %{
      name: "Cowpea leaves",
      scientific_name: "Vigna unguiculata",
      aliases: [
        {"Cowpea leaves", nil},
        {"Cowpeas", "May refer to the grain or leafy vegetable use"}
      ]
    },
    %{
      name: "Jute mallow",
      scientific_name: "Corchorus olitorius",
      aliases: [
        {"Mlenda", "Local name used in Kenya"},
        {"Jute mallow", nil}
      ]
    },
    %{
      name: "Slenderleaf",
      scientific_name: "Crotalaria brevidens",
      aliases: [
        {"Mitoo", "Common local name; species names may vary"},
        {"Slenderleaf", nil}
      ]
    },
    %{
      name: "Pumpkin leaves",
      scientific_name: "Cucurbita species",
      aliases: [
        {"Pumpkin leaves", nil},
        {"Pumpkin", "May refer to the fruit crop rather than leaf use"}
      ]
    }
  ]

  @deferred_conditions [
    {:pest, "Aphids"},
    {:pest, "Whiteflies"},
    {:pest, "Spider mites"},
    {:pest, "Leaf miners"},
    {:pest, "Caterpillars"},
    {:pest, "Flea beetles"},
    {:pest, "Thrips"},
    {:pest, "Root-knot nematodes"},
    {:disease, "Damping-off"},
    {:disease, "Leaf spots"},
    {:disease, "Anthracnose"},
    {:disease, "Downy mildew"},
    {:disease, "Powdery mildew"},
    {:disease, "Bacterial leaf spot"},
    {:disease, "Root rot"},
    {:disease, "Mosaic/viral symptoms"}
  ]

  def seed do
    {:ok, source} = seed_source()

    Enum.each(@crops, fn crop ->
      {:ok, crop_record} = seed_crop(crop, source)

      Enum.each(crop.aliases, fn {alias_name, ambiguity_note} ->
        seed_alias(crop_record, alias_name, ambiguity_note)
      end)
    end)

    Enum.each(@deferred_conditions, fn {kind, name} ->
      seed_deferred_condition(kind, name)
    end)

    :ok
  end

  defp seed_source do
    case Repo.get_by(Source, title: "AIV MVP Scope and Crop Taxonomy") do
      nil ->
        Knowledge.create_source(%{
          title: "AIV MVP Scope and Crop Taxonomy",
          publisher: "TraceyOnim/aiv-plant-doctor",
          citation:
            "Accepted V1 crop taxonomy and diagnostic scope recorded in project issues #7 and #8.",
          url: "https://github.com/TraceyOnim/aiv-plant-doctor/issues/8",
          status: :trusted,
          trusted_by: "AIV project owner",
          trusted_at: @reviewed_at
        })

      source ->
        {:ok, source}
    end
  end

  defp seed_crop(crop, source) do
    case Repo.get_by(AivPlantDoctor.Knowledge.Crop, scientific_name: crop.scientific_name) do
      nil ->
        Knowledge.create_crop(%{
          name: crop.name,
          scientific_name: crop.scientific_name,
          approval_status: :approved,
          source_id: source.id,
          reviewed_by: "AIV project owner",
          reviewed_at: @reviewed_at
        })

      existing ->
        {:ok, existing}
    end
  end

  defp seed_alias(crop, alias_name, ambiguity_note) do
    case Repo.get_by(CropAlias, crop_id: crop.id, alias_name: alias_name) do
      nil ->
        Knowledge.create_crop_alias(%{
          crop_id: crop.id,
          alias_name: alias_name,
          ambiguity_note: ambiguity_note
        })

      _existing ->
        {:ok, nil}
    end
  end

  defp seed_deferred_condition(kind, name) do
    query =
      from condition in AivPlantDoctor.Knowledge.Condition,
        where: condition.name == ^name and condition.kind == ^kind

    case Repo.one(query) do
      nil ->
        Knowledge.create_condition(%{
          name: name,
          kind: kind,
          approval_status: :deferred
        })

      existing ->
        {:ok, existing}
    end
  end
end
