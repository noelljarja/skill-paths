defmodule SkillPathsWeb.Router do
  use SkillPathsWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {SkillPathsWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", SkillPathsWeb do
    pipe_through :browser

    live_session :default, on_mount: [{SkillPathsWeb.LLMHooks, :default}] do
      live "/", ProfileLive.Index, :index
      live "/profiles/from-cv", ProfileLive.FromCV, :new
      live "/profiles/from-github", ProfileLive.FromGitHub, :new
      live "/profiles/:id", ProfileLive.Skills, :skills
      live "/profiles/:id/unlock", ProfileLive.Unlock, :unlock
      live "/profiles/:id/goal", ProfileLive.Goal, :goal
      live "/profiles/:id/path", ProfileLive.Path, :path
      live "/profiles/:id/jobs", ProfileLive.Jobs, :jobs
    end

    # PIN actions write the session cookie, so they're plain form posts.
    post "/profiles/:id/unlock", ProfilePinController, :unlock
    post "/profiles/:id/pin", ProfilePinController, :set
    delete "/profiles/:id/pin", ProfilePinController, :remove
    post "/profiles/:id/lock", ProfilePinController, :lock
  end

  # Other scopes may use custom stacks.
  # scope "/api", SkillPathsWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard in development
  if Application.compile_env(:skill_paths, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: SkillPathsWeb.Telemetry
    end
  end
end
