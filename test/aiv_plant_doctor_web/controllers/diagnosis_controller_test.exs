defmodule AivPlantDoctorWeb.DiagnosisControllerTest do
  use AivPlantDoctorWeb.ConnCase, async: true

  alias AivPlantDoctor.Knowledge
  alias AivPlantDoctor.Repo
  alias AivPlantDoctor.Uploads.ImageUpload

  import ExUnit.Callbacks

  @png_signature <<137, 80, 78, 71, 13, 10, 26, 10>>
  @reviewed_at ~U[2026-12-03 00:00:00Z]

  test "processes a supported mock response and attaches published knowledge", %{conn: conn} do
    {image_id, access_token} = upload_consent_ed_image()
    source = trusted_source("Supported mock source")
    crop = approved_crop(source, "Diagnosis amaranth", "Amaranthus diagnosis test")
    condition = approved_condition(source, "Diagnosis leaf spot")

    {:ok, crop_condition} =
      Knowledge.create_crop_condition(%{
        crop_id: crop.id,
        condition_id: condition.id,
        status: :supported,
        source_id: source.id,
        reviewed_by: "Agronomist",
        reviewed_at: @reviewed_at
      })

    {:ok, _recommendation} =
      Knowledge.create_recommendation(%{
        crop_condition_id: crop_condition.id,
        kind: :prevention,
        guidance: "Use field sanitation and remove infected plant material.",
        status: :published,
        source_id: source.id,
        reviewed_by: "Agronomist",
        reviewed_at: @reviewed_at
      })

    conn =
      post(conn, "/api/diagnoses", %{
        "image_id" => image_id,
        "access_token" => access_token,
        "crop" => crop.name,
        "scenario" => "supported"
      })

    assert %{
             "outcome" => "supported",
             "crop" => "Diagnosis amaranth",
             "evidence" => [_evidence],
             "uncertainty" => "low",
             "severity" => "unknown",
             "recommendations" => [recommendation],
             "escalation_required" => false,
             "additional_photos_requested" => false
           } = json_response(conn, 202)

    assert recommendation["guidance"] ==
             "Use field sanitation and remove infected plant material."

    cleanup_upload(image_id)
  end

  test "uncertain and insufficient evidence outcomes request more evidence without recommendations",
       %{conn: _conn} do
    {image_id, access_token} = upload_consent_ed_image()

    for scenario <- ["uncertain", "insufficient_evidence"] do
      conn =
        post(build_conn(), "/api/diagnoses", %{
          "image_id" => image_id,
          "access_token" => access_token,
          "crop" => "African nightshade",
          "scenario" => scenario
        })

      result = json_response(conn, 202)
      assert result["outcome"] == scenario
      assert result["possible_class"] == nil
      assert result["recommendations"] == []
      assert result["additional_photos_requested"]
      assert result["uncertainty"] in ["high", "unknown"]
    end

    cleanup_upload(image_id)
  end

  test "unsupported outcomes preserve escalation without treatment", %{conn: conn} do
    {image_id, access_token} = upload_consent_ed_image()

    conn =
      post(conn, "/api/diagnoses", %{
        "image_id" => image_id,
        "access_token" => access_token,
        "crop" => "Unsupported crop",
        "scenario" => "unsupported"
      })

    assert %{
             "outcome" => "unsupported",
             "possible_class" => nil,
             "recommendations" => [],
             "escalation_required" => true,
             "additional_photos_requested" => true
           } = json_response(conn, 202)

    cleanup_upload(image_id)
  end

  test "rejects invalid images and scenarios", %{conn: conn} do
    conn =
      post(conn, "/api/diagnoses", %{
        "image_id" => Ecto.UUID.generate(),
        "access_token" => String.duplicate("x", 43),
        "crop" => "African nightshade",
        "scenario" => "uncertain"
      })

    assert %{"error" => %{"code" => "image_not_found"}} = json_response(conn, 404)

    conn =
      post(build_conn(), "/api/diagnoses", %{
        "image_id" => Ecto.UUID.generate(),
        "access_token" => String.duplicate("x", 43),
        "crop" => "African nightshade",
        "scenario" => "invented"
      })

    assert %{"error" => %{"code" => "invalid_scenario"}} = json_response(conn, 422)
  end

  defp upload_consent_ed_image do
    contents = png_image()
    path = Path.join(System.tmp_dir!(), "aiv-diagnosis-test-#{Ecto.UUID.generate()}")
    File.write!(path, contents)
    on_exit(fn -> File.rm(path) end)

    upload = %Plug.Upload{path: path, filename: "private.png", content_type: "image/png"}

    assert {:ok, image, access_token} =
             AivPlantDoctor.Uploads.store_image(upload, "true")

    {image.id, access_token}
  end

  defp cleanup_upload(id) do
    image = Repo.get!(ImageUpload, id)
    [adapter: adapter, opts: opts] = Application.fetch_env!(:aiv_plant_doctor, :image_storage)

    on_exit(fn -> adapter.delete(image.storage_key, opts) end)
  end

  defp trusted_source(title) do
    assert {:ok, source} =
             Knowledge.create_source(%{
               title: title,
               publisher: "Agricultural research institute",
               citation: "Reviewed test reference",
               status: :trusted,
               trusted_by: "Agronomist",
               trusted_at: @reviewed_at
             })

    source
  end

  defp approved_crop(source, name, scientific_name) do
    assert {:ok, crop} =
             Knowledge.create_crop(%{
               name: name,
               scientific_name: scientific_name,
               approval_status: :approved,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    crop
  end

  defp approved_condition(source, name) do
    assert {:ok, condition} =
             Knowledge.create_condition(%{
               name: name,
               kind: :disease,
               approval_status: :approved,
               source_id: source.id,
               reviewed_by: "Agronomist",
               reviewed_at: @reviewed_at
             })

    condition
  end

  defp png_image do
    ihdr = <<1::32, 1::32, 8, 2, 0, 0, 0>>
    scanline = :zlib.compress(<<0, 0, 0, 0>>)

    @png_signature <>
      png_chunk("IHDR", ihdr) <> png_chunk("IDAT", scanline) <> png_chunk("IEND", <<>>)
  end

  defp png_chunk(type, data) do
    crc = :erlang.crc32(type <> data)
    <<byte_size(data)::32, type::binary, data::binary, crc::32>>
  end
end
