defmodule AivPlantDoctorWeb.Router do
  use AivPlantDoctorWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {AivPlantDoctorWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", AivPlantDoctorWeb do
    pipe_through :api

    get "/knowledge/search", KnowledgeController, :search
    post "/uploads", UploadsController, :create
    get "/uploads/:id", UploadsController, :show
    post "/diagnoses", DiagnosisController, :create
  end

  scope "/", AivPlantDoctorWeb do
    pipe_through :browser

    get "/", PageController, :home
    post "/diagnose", PageController, :diagnose
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:aiv_plant_doctor, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: AivPlantDoctorWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
