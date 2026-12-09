defmodule AivPlantDoctorWeb.PageControllerTest do
  use AivPlantDoctorWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    html = html_response(conn, 200)
    assert html =~ "AIV Plant Doctor"
    assert html =~ "Check an AIV plant image"
    assert html =~ "diagnosis-form"
  end

  test "POST /diagnose requires an image and consent", %{conn: conn} do
    conn =
      post(conn, ~p"/diagnose", %{
        "diagnosis" => %{"crop" => "Amaranth", "scenario" => "uncertain"}
      })

    html = html_response(conn, 200)
    assert html =~ "diagnosis-error"
    assert html =~ "Choose a valid JPEG or PNG image"
  end
end
