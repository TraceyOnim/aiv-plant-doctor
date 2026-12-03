defmodule AivPlantDoctorWeb.UploadsControllerTest do
  use AivPlantDoctorWeb.ConnCase, async: true

  alias AivPlantDoctor.Repo
  alias AivPlantDoctor.Uploads.ImageUpload
  import Bitwise, only: [band: 2]

  @png_signature <<137, 80, 78, 71, 13, 10, 26, 10>>

  test "uploads a consented image and retrieves the stored bytes", %{conn: conn} do
    contents = png_image()
    upload = temporary_upload(contents, "private-filename.png", "text/plain")

    conn =
      post(conn, "/api/uploads", %{
        "image" => upload,
        "consent" => "true"
      })

    assert %{
             "id" => id,
             "content_type" => "image/png",
             "byte_size" => reported_size,
             "access_token" => access_token
           } = json_response(conn, 201)

    assert reported_size == byte_size(contents)
    assert get_resp_header(conn, "cache-control") == ["no-store"]
    cleanup_stored_image(id, "png")

    conn = get(build_conn(), "/api/uploads/#{id}")
    assert %{"error" => %{"code" => "image_not_found"}} = json_response(conn, 404)

    conn =
      build_conn()
      |> put_req_header("x-upload-token", String.duplicate("x", 43))
      |> get("/api/uploads/#{id}")

    assert %{"error" => %{"code" => "image_not_found"}} = json_response(conn, 404)

    conn =
      build_conn()
      |> put_req_header("x-upload-token", access_token)
      |> get("/api/uploads/#{id}")

    assert response(conn, 200) == contents
    assert get_resp_header(conn, "content-type") == ["image/png"]
    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
    assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]

    image = Repo.get!(ImageUpload, id)
    assert image.content_type == "image/png"
    assert image.byte_size == byte_size(contents)
    assert image.consented_at
    refute image.storage_key =~ "private-filename"

    [adapter: _adapter, opts: opts] = Application.fetch_env!(:aiv_plant_doctor, :image_storage)
    stored_file = File.stat!(Path.join(Keyword.fetch!(opts, :directory), image.storage_key))
    assert band(stored_file.mode, 0o777) == 0o600
  end

  test "requires explicit consent", %{conn: conn} do
    upload = temporary_upload(png_image(), "image.png", "image/png")
    conn = post(conn, "/api/uploads", %{"image" => upload})

    assert %{"error" => %{"code" => "consent_required"}} = json_response(conn, 422)
  end

  test "accepts JPEG images based on their contents", %{conn: conn} do
    contents = jpeg_image()
    upload = temporary_upload(contents, "image.png", "text/plain")

    conn =
      post(conn, "/api/uploads", %{
        "image" => upload,
        "consent" => "true"
      })

    assert %{"id" => id, "content_type" => "image/jpeg", "access_token" => access_token} =
             json_response(conn, 201)

    cleanup_stored_image(id, "jpg")

    conn =
      build_conn()
      |> put_req_header("x-upload-token", access_token)
      |> get("/api/uploads/#{id}")

    assert response(conn, 200) == contents
    assert get_resp_header(conn, "content-type") == ["image/jpeg"]
  end

  test "rejects corrupt images and unsupported file contents", %{conn: _conn} do
    image = png_image()
    last_byte = :binary.last(image) |> Bitwise.bxor(1)
    corrupt_png = binary_part(image, 0, byte_size(image) - 1) <> <<last_byte>>

    for contents <- ["not an image", corrupt_png] do
      upload = temporary_upload(contents, "image.png", "image/png")

      conn =
        post(build_conn(), "/api/uploads", %{
          "image" => upload,
          "consent" => "true"
        })

      assert %{"error" => %{"code" => "invalid_image"}} = json_response(conn, 422)
    end
  end

  test "rejects files larger than the configured maximum", %{conn: conn} do
    contents = :binary.copy(<<0>>, 5_242_881)
    upload = temporary_upload(contents, "large.png", "image/png")

    conn =
      post(conn, "/api/uploads", %{
        "image" => upload,
        "consent" => "true"
      })

    assert %{"error" => %{"code" => "image_too_large"}} = json_response(conn, 413)
  end

  test "returns not found for an invalid upload id", %{conn: conn} do
    conn = get(conn, "/api/uploads/not-a-uuid")
    assert %{"error" => %{"code" => "image_not_found"}} = json_response(conn, 404)
  end

  defp temporary_upload(contents, filename, content_type) do
    path = Path.join(System.tmp_dir!(), "aiv-upload-test-#{Ecto.UUID.generate()}")
    File.write!(path, contents)
    on_exit(fn -> File.rm(path) end)
    %Plug.Upload{path: path, filename: filename, content_type: content_type}
  end

  defp cleanup_stored_image(id, extension) do
    [adapter: adapter, opts: opts] = Application.fetch_env!(:aiv_plant_doctor, :image_storage)
    on_exit(fn -> adapter.delete("#{id}.#{extension}", opts) end)
  end

  defp png_image do
    ihdr = <<1::32, 1::32, 8, 2, 0, 0, 0>>
    scanline = :zlib.compress(<<0, 0, 0, 0>>)

    @png_signature <>
      png_chunk("IHDR", ihdr) <> png_chunk("IDAT", scanline) <> png_chunk("IEND", <<>>)
  end

  defp jpeg_image do
    soi = <<255, 216>>
    frame = <<255, 192, 0, 11, 8, 0, 1, 0, 1, 1, 1, 17, 0>>
    scan_header = <<255, 218, 0, 8, 1, 1, 0, 0, 63, 0>>
    soi <> frame <> scan_header <> <<0, 255, 217>>
  end

  defp png_chunk(type, data) do
    crc = :erlang.crc32(type <> data)
    <<byte_size(data)::32, type::binary, data::binary, crc::32>>
  end
end
