defmodule AivPlantDoctorWeb.KnowledgeControllerTest do
  use AivPlantDoctorWeb.ConnCase, async: true

  alias AivPlantDoctor.Knowledge

  @reviewed_at ~U[2026-12-03 00:00:00Z]

  test "search returns crop-specific supported knowledge with review and source provenance", %{
    conn: conn
  } do
    knowledge = supported_knowledge("Amaranth", "Leaf spot", "Leaf spots")

    conn =
      get(conn, "/api/knowledge/search", %{
        "query" => "spots",
        "crop" => "callaloo",
        "condition" => "Leaf",
        "kind" => "disease"
      })

    assert %{
             "outcome" => "found",
             "results" => [
               %{
                 "status" => "supported",
                 "crop" => %{
                   "name" => "Amaranth",
                   "aliases" => [%{"name" => "callaloo"}],
                   "source" => %{"status" => "trusted"},
                   "review" => %{"reviewed_by" => "Agronomist"}
                 },
                 "condition" => %{
                   "name" => "Leaf spot",
                   "kind" => "disease",
                   "source" => %{"status" => "trusted"}
                 },
                 "symptoms" => [
                   %{
                     "name" => "Leaf spots",
                     "evidence_status" => "verified",
                     "source" => %{"status" => "trusted"}
                   }
                 ],
                 "recommendations" => [
                   %{
                     "kind" => "prevention",
                     "status" => "published",
                     "source" => %{"status" => "trusted"}
                   }
                 ]
               }
             ]
           } = json_response(conn, 200)

    assert knowledge.crop_condition_id
  end

  test "unreviewed and unsupported classes are hidden and yield an uncertain outcome", %{
    conn: conn
  } do
    source = trusted_source()
    crop = approved_crop(source, "Nightshade")
    condition = approved_condition(source, "Unsupported class", :disease)

    assert {:ok, _association} =
             Knowledge.create_crop_condition(%{
               crop_id: crop.id,
               condition_id: condition.id,
               status: :unsupported
             })

    conn = get(conn, "/api/knowledge/search", %{"condition" => "Unsupported class"})

    assert %{
             "outcome" => "uncertain",
             "message" => message,
             "results" => []
           } = json_response(conn, 200)

    assert message =~ "not a diagnosis"
    refute message =~ "Unsupported class"
  end

  test "unapproved crop and condition records are not exposed", %{conn: conn} do
    source = trusted_source()

    assert {:ok, crop} =
             Knowledge.create_crop(%{
               name: "Proposed crop",
               scientific_name: "Test proposed crop",
               source_id: source.id
             })

    assert {:ok, condition} =
             Knowledge.create_condition(%{
               name: "Proposed condition",
               kind: :disease,
               source_id: source.id
             })

    assert {:ok, _association} =
             Knowledge.create_crop_condition(%{
               crop_id: crop.id,
               condition_id: condition.id,
               status: :unreviewed
             })

    conn = get(conn, "/api/knowledge/search", %{"query" => "Proposed"})

    assert %{"outcome" => "uncertain", "results" => []} = json_response(conn, 200)
  end

  test "only published recommendations with trusted sources are exposed", %{conn: conn} do
    knowledge = supported_knowledge("Spider plant", "Supported pest", "Visible damage")

    assert {:ok, _draft} =
             Knowledge.create_recommendation(%{
               crop_condition_id: knowledge.crop_condition_id,
               kind: :management,
               guidance: "Draft guidance that must stay hidden."
             })

    conn = get(conn, "/api/knowledge/search", %{})
    response = json_response(conn, 200)
    recommendations = get_in(response, ["results", Access.at(0), "recommendations"])

    assert response["outcome"] == "found"
    assert length(recommendations) == 1
    assert hd(recommendations)["status"] == "published"
    refute inspect(recommendations) =~ "Draft guidance"
  end

  test "search terms can match published recommendation guidance", %{conn: conn} do
    supported_knowledge("Jute mallow", "Supported disease", "Visible symptom")

    conn =
      get(conn, "/api/knowledge/search", %{
        "query" => "Synthetic reviewed guidance"
      })

    assert %{
             "outcome" => "found",
             "results" => [
               %{
                 "recommendations" => [
                   %{"guidance" => "Synthetic reviewed guidance for API tests."}
                 ]
               }
             ]
           } = json_response(conn, 200)
  end

  test "invalid search parameters return a client error", %{conn: conn} do
    conn = get(conn, "/api/knowledge/search", %{"kind" => "unknown"})
    assert %{"error" => %{"code" => "invalid_search_parameters"}} = json_response(conn, 422)

    conn = get(conn, "/api/knowledge/search", %{"query" => String.duplicate("x", 121)})
    assert %{"error" => %{"code" => "invalid_search_parameters"}} = json_response(conn, 422)
  end

  defp supported_knowledge(crop_name, condition_name, symptom_name) do
    source = trusted_source()
    crop = approved_crop(source, crop_name)
    condition = approved_condition(source, condition_name, :disease)

    assert {:ok, _crop_alias} =
             Knowledge.create_crop_alias(%{
               crop_id: crop.id,
               alias_name: "callaloo"
             })

    assert {:ok, crop_condition} =
             Knowledge.create_crop_condition(%{
               crop_id: crop.id,
               condition_id: condition.id,
               status: :supported,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    assert {:ok, symptom} =
             Knowledge.create_symptom(%{
               name: symptom_name,
               description: "An observable symptom for API tests."
             })

    assert {:ok, _association} =
             Knowledge.create_condition_symptom(%{
               condition_id: condition.id,
               symptom_id: symptom.id,
               evidence_status: :verified,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    assert {:ok, _recommendation} =
             Knowledge.create_recommendation(%{
               crop_condition_id: crop_condition.id,
               kind: :prevention,
               guidance: "Synthetic reviewed guidance for API tests.",
               status: :published,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    %{crop_condition_id: crop_condition.id}
  end

  defp trusted_source do
    assert {:ok, source} =
             Knowledge.create_source(%{
               title: "Test agricultural reference",
               publisher: "Test publisher",
               citation: "Synthetic test citation",
               status: :trusted,
               trusted_by: "Agronomist",
               trusted_at: @reviewed_at
             })

    source
  end

  defp approved_crop(source, name) do
    assert {:ok, crop} =
             Knowledge.create_crop(%{
               name: name,
               scientific_name: "Test #{name}",
               approval_status: :approved,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    crop
  end

  defp approved_condition(source, name, kind) do
    assert {:ok, condition} =
             Knowledge.create_condition(%{
               name: name,
               kind: kind,
               approval_status: :approved,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    condition
  end
end
