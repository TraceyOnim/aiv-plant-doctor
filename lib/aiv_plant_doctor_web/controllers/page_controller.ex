defmodule AivPlantDoctorWeb.PageController do
  use AivPlantDoctorWeb, :controller

  import Phoenix.Component, only: [to_form: 2]

  alias AivPlantDoctor.{Diagnosis, Uploads}

  @crops [
    "African nightshade",
    "Amaranth",
    "Spider plant",
    "Cowpea leaves",
    "Jute mallow",
    "Slenderleaf",
    "Pumpkin leaves"
  ]

  def home(conn, _params) do
    render_home(conn, nil)
  end

  def diagnose(conn, %{"diagnosis" => diagnosis_params} = params) do
    case Uploads.store_image(
           Map.get(diagnosis_params, "image"),
           Map.get(diagnosis_params, "consent")
         ) do
      {:ok, image_upload, access_token} ->
        request_params = %{
          "image_id" => image_upload.id,
          "access_token" => access_token,
          "crop" => Map.get(diagnosis_params, "crop"),
          "scenario" => Map.get(diagnosis_params, "scenario")
        }

        case Diagnosis.diagnose(request_params) do
          {:ok, result} ->
            render_home(conn, result, Map.get(params, "diagnosis", %{}))

          {:error, _reason} ->
            render_home(
              conn,
              nil,
              Map.get(params, "diagnosis", %{}),
              "The mock diagnosis could not be processed."
            )
        end

      {:error, :consent_required} ->
        render_home(
          conn,
          nil,
          Map.get(params, "diagnosis", %{}),
          "Your consent is required before an image can be processed."
        )

      {:error, :file_too_large} ->
        render_home(
          conn,
          nil,
          Map.get(params, "diagnosis", %{}),
          "Choose an image that is 5 MB or smaller."
        )

      {:error, _reason} ->
        render_home(
          conn,
          nil,
          Map.get(params, "diagnosis", %{}),
          "Choose a valid JPEG or PNG image."
        )
    end
  end

  def diagnose(conn, _params) do
    render_home(conn, nil, %{}, "Choose an image and complete the diagnosis form.")
  end

  defp render_home(conn, result, diagnosis_params \\ %{}, error \\ nil) do
    safe_form_params = Map.take(diagnosis_params, ["crop", "scenario", "consent"])

    form_params =
      Map.merge(
        %{"crop" => "African nightshade", "scenario" => "uncertain", "consent" => "true"},
        safe_form_params
      )

    conn
    |> assign(:form, to_form(form_params, as: :diagnosis))
    |> assign(:crops, @crops)
    |> assign(:result, result)
    |> assign(:diagnosis_error, error)
    |> render(:home)
  end
end
