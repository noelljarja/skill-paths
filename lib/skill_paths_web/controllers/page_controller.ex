defmodule SkillPathsWeb.PageController do
  use SkillPathsWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
