defmodule AivPlantDoctorWeb.UploadsController do
  use AivPlantDoctorWeb, :controller

  alias AivPlantDoctor.Uploads

  def create(conn, %{"image" => %Plug.Upload{} = upload} = params) do
    case Uploads.store_image(upload, Map.get(params, "consent")) do
      {:ok, image_upload, access_token} ->
        conn
        |> put_status(:created)
        |> put_resp_header("cache-control", "no-store")
        |> json(%{
          id: image_upload.id,
          content_type: image_upload.content_type,
          byte_size: image_upload.byte_size,
          access_token: access_token
        })

      {:error, :consent_required} ->
        error_response(
          conn,
          :unprocessable_entity,
          "consent_required",
          "Explicit image-upload consent is required."
        )

      {:error, :file_too_large} ->
        error_response(
          conn,
          413,
          "image_too_large",
          "Images must be 5 MB or smaller."
        )

      {:error, :invalid_image} ->
        error_response(
          conn,
          :unprocessable_entity,
          "invalid_image",
          "Upload a valid JPEG or PNG image."
        )

      {:error, :storage_unconfigured} ->
        error_response(
          conn,
          :service_unavailable,
          "storage_unavailable",
          "Image storage is not configured."
        )

      {:error, {:storage_error, _reason}} ->
        error_response(
          conn,
          :service_unavailable,
          "storage_unavailable",
          "The image could not be stored."
        )

      {:error, {:storage_cleanup_failed, _reason}} ->
        error_response(
          conn,
          :service_unavailable,
          "storage_unavailable",
          "The image could not be stored."
        )

      {:error, {:file_read_failed, _reason}} ->
        error_response(
          conn,
          :unprocessable_entity,
          "invalid_image",
          "The uploaded file could not be read."
        )

      {:error, %Ecto.Changeset{}} ->
        error_response(
          conn,
          :unprocessable_entity,
          "invalid_image_metadata",
          "The image metadata is invalid."
        )
    end
  end

  def create(conn, _params) do
    error_response(
      conn,
      :unprocessable_entity,
      "image_required",
      "Include an image file and explicit consent."
    )
  end

  def show(conn, %{"id" => id}) do
    access_token = List.first(get_req_header(conn, "x-upload-token"))

    case Uploads.get_image(id, access_token) do
      {:ok, image_upload, contents} ->
        conn
        |> put_resp_header("content-type", image_upload.content_type)
        |> put_resp_header("cache-control", "private, no-store")
        |> put_resp_header("x-content-type-options", "nosniff")
        |> send_resp(:ok, contents)

      {:error, :not_found} ->
        error_response(conn, :not_found, "image_not_found", "The requested image was not found.")

      {:error, :storage_unconfigured} ->
        error_response(
          conn,
          :service_unavailable,
          "storage_unavailable",
          "Image storage is not configured."
        )

      {:error, {:storage_error, _reason}} ->
        error_response(
          conn,
          :service_unavailable,
          "storage_unavailable",
          "The requested image is unavailable."
        )
    end
  end

  defp error_response(conn, status, code, detail) do
    conn
    |> put_status(status)
    |> json(%{error: %{code: code, detail: detail}})
  end
end
