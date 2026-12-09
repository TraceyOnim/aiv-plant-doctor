defmodule AivPlantDoctorWeb.DiagnosisController do
  use AivPlantDoctorWeb, :controller

  alias AivPlantDoctor.Diagnosis

  def create(conn, params) do
    case Diagnosis.diagnose(params) do
      {:ok, result} ->
        conn
        |> put_status(:accepted)
        |> put_resp_header("cache-control", "no-store")
        |> json(result)

      {:error, :invalid_request} ->
        error_response(
          conn,
          :unprocessable_entity,
          "invalid_request",
          "Include image_id, access_token, crop, and scenario."
        )

      {:error, :invalid_scenario} ->
        error_response(
          conn,
          :unprocessable_entity,
          "invalid_scenario",
          "Scenario must be supported, uncertain, unsupported, or insufficient_evidence."
        )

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
          "The image could not be read."
        )
    end
  end

  defp error_response(conn, status, code, detail) do
    conn
    |> put_status(status)
    |> json(%{error: %{code: code, detail: detail}})
  end
end
