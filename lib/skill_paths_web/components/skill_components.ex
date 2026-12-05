defmodule SkillPathsWeb.SkillComponents do
  @moduledoc "UI pieces shared by the profile pages."
  use Phoenix.Component
  use Phoenix.VerifiedRoutes, endpoint: SkillPathsWeb.Endpoint, router: SkillPathsWeb.Router

  import SkillPathsWeb.CoreComponents, only: [icon: 1]

  alias SkillPaths.Agent.Result
  alias SkillPaths.Skills

  attr :profile, :map, required: true
  attr :active, :atom, required: true, values: [:skills, :goal, :path, :jobs]

  @doc "Profile title with the three capability tabs."
  def profile_header(assigns) do
    ~H"""
    <div class="space-y-4">
      <.link navigate={~p"/"} class="text-sm opacity-70 hover:opacity-100">
        <.icon name="hero-arrow-left-micro" class="size-4" /> All profiles
      </.link>
      <div class="flex flex-wrap items-end justify-between gap-2">
        <div>
          <h1 class="text-2xl font-semibold tracking-tight">{@profile.name}</h1>
          <p class="text-sm opacity-70">
            {@profile.years_experience} years of experience · Goal ({@profile.goal_type}):
            <span class="font-medium">{@profile.goal_text || "not set yet"}</span>
          </p>
          <a
            :if={@profile.github_url}
            id="profile-github"
            href={@profile.github_url}
            target="_blank"
            rel="noopener noreferrer"
            class="link link-hover inline-flex items-center gap-1 text-sm opacity-70"
          >
            <.icon name="hero-code-bracket-micro" class="size-4" />
            {String.replace_prefix(@profile.github_url, "https://", "")}
          </a>
        </div>
        <.form
          :if={@profile.pin_hash}
          for={%{}}
          id="lock-profile"
          action={~p"/profiles/#{@profile}/lock"}
          method="post"
        >
          <button type="submit" class="btn btn-ghost btn-sm" title="Lock this profile on this browser">
            <.icon name="hero-lock-closed" class="size-4" /> Lock
          </button>
        </.form>
      </div>
      <nav class="flex gap-1 border-b border-base-300" aria-label="Profile sections">
        <.tab navigate={~p"/profiles/#{@profile}"} active={@active == :skills} id="tab-skills">
          <.icon name="hero-user-circle" class="size-4" /> 1 · Skill profile
        </.tab>
        <.tab navigate={~p"/profiles/#{@profile}/goal"} active={@active == :goal} id="tab-goal">
          <.icon name="hero-flag" class="size-4" /> 2 · Goal & gap
        </.tab>
        <.tab navigate={~p"/profiles/#{@profile}/path"} active={@active == :path} id="tab-path">
          <.icon name="hero-map" class="size-4" /> 3 · Learning path
        </.tab>
        <.tab navigate={~p"/profiles/#{@profile}/jobs"} active={@active == :jobs} id="tab-jobs">
          <.icon name="hero-briefcase" class="size-4" /> 4 · Jobs
        </.tab>
      </nav>
    </div>
    """
  end

  attr :navigate, :string, required: true
  attr :active, :boolean, default: false
  attr :id, :string, required: true
  slot :inner_block, required: true

  defp tab(assigns) do
    ~H"""
    <.link
      navigate={@navigate}
      id={@id}
      class={[
        "-mb-px flex items-center gap-1.5 border-b-2 px-3 py-2 text-sm transition-colors",
        if(@active,
          do: "border-primary font-medium",
          else: "border-transparent opacity-70 hover:opacity-100"
        )
      ]}
    >
      {render_slot(@inner_block)}
    </.link>
    """
  end

  attr :level, :integer, required: true

  def level_badge(assigns) do
    ~H"""
    <span class="badge badge-sm badge-outline whitespace-nowrap">
      {@level} · {Skills.level_name(@level)}
    </span>
    """
  end

  attr :result, Result, required: true
  attr :id, :string, required: true

  @doc "Where an agent result came from: an LLM (with fallback trace) or offline."
  def source_badge(assigns) do
    ~H"""
    <p
      id={@id}
      class={[
        "flex items-start gap-1.5 rounded-lg px-2.5 py-1.5 text-xs",
        if(@result.source == :llm, do: "bg-primary/10", else: "bg-warning/15")
      ]}
    >
      <.icon
        name={if(@result.source == :llm, do: "hero-sparkles-micro", else: "hero-signal-slash-micro")}
        class="mt-px size-4 shrink-0"
      />
      <span>{Result.explain(@result)}</span>
    </p>
    """
  end

  attr :id, :string, default: "skill-names"

  @doc "Native autocomplete for skill inputs (`list=\"skill-names\"`)."
  def skill_datalist(assigns) do
    ~H"""
    <datalist id={@id}>
      <option :for={skill <- Skills.all()} value={skill.name} />
    </datalist>
    """
  end

  @doc "Options for a level select: [{\"3 · Intermediate\", 3}, …]."
  def level_options, do: Enum.map(Skills.levels(), &{"#{&1} · #{Skills.level_name(&1)}", &1})

  attr :class, :string, default: ""

  def spinner(assigns) do
    ~H"""
    <span class={["loading loading-spinner loading-sm", @class]} aria-hidden="true" />
    """
  end
end
