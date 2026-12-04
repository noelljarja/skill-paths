defmodule SkillPaths.Goals.Templates do
  @moduledoc """
  Curated goals that map common roles to skills in the graph.

  They are the offline answer to "what does this goal need?" when no LLM is
  available, and a starting point the learner can pick by hand. Skill names
  are resolved to graph ids at compile time, so a typo fails the build.
  """

  alias SkillPaths.Skills

  @templates [
    %{
      key: "backend_python",
      name: "Backend Developer (Python)",
      keywords: ~w(backend python api django fastapi flask server),
      skills: [
        {"Python", 4},
        {"FastAPI", 3},
        {"Django", 2},
        {"SQL", 3},
        {"PostgreSQL", 3},
        {"REST API", 3},
        {"Docker", 3},
        {"Redis", 2},
        {"Linux", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "backend_java",
      name: "Backend Developer (Java)",
      keywords: ~w(java spring microservices enterprise jvm),
      skills: [
        {"Java", 4},
        {"Spring Boot", 4},
        {"SQL", 3},
        {"PostgreSQL", 3},
        {"Microservices", 3},
        {"REST API", 3},
        {"RabbitMQ", 2},
        {"Docker", 3},
        {"Kubernetes", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "frontend_react",
      name: "Frontend Developer (React)",
      keywords: ~w(frontend front-end react ui web spa interface),
      skills: [
        {"HTML", 3},
        {"CSS", 3},
        {"JavaScript", 4},
        {"TypeScript", 3},
        {"React.js", 4},
        {"Next.js", 2},
        {"Tailwind", 2},
        {"Vite", 2},
        {"Jest", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "fullstack_node",
      name: "Full-stack Developer (Node.js)",
      keywords: ~w(fullstack full-stack node nodejs express javascript typescript saas),
      skills: [
        {"JavaScript", 4},
        {"TypeScript", 3},
        {"Node.js", 3},
        {"Express.js", 3},
        {"React.js", 3},
        {"PostgreSQL", 3},
        {"REST API", 3},
        {"Docker", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "devops",
      name: "DevOps / Cloud Engineer",
      keywords: ~w(devops cloud sre infrastructure kubernetes platform deploy deployment ci cd),
      skills: [
        {"Linux", 4},
        {"Bash", 3},
        {"Docker", 4},
        {"Kubernetes", 3},
        {"Terraform", 3},
        {"AWS", 3},
        {"GitHub Actions", 3},
        {"Grafana", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "ai_engineer",
      name: "AI Engineer",
      keywords: ~w(ai llm rag chatbot bot gpt agent agents genai assistant embeddings),
      skills: [
        {"Python", 4},
        {"AI Engineering", 3},
        {"Prompt Engineering", 3},
        {"OpenAI API", 3},
        {"LangChain", 3},
        {"RAG", 3},
        {"Machine Learning", 2},
        {"FastAPI", 2},
        {"Docker", 2}
      ]
    },
    %{
      key: "data_engineer",
      name: "Data Engineer",
      keywords: ~w(data etl pipeline pipelines analytics warehouse reporting),
      skills: [
        {"Python", 4},
        {"SQL", 4},
        {"PostgreSQL", 3},
        {"Pandas", 3},
        {"Data Engineering", 3},
        {"Data Analytics", 2},
        {"AWS", 2},
        {"Docker", 2}
      ]
    },
    %{
      key: "mobile_flutter",
      name: "Mobile Developer (Flutter)",
      keywords: ~w(mobile flutter dart android ios app apps),
      skills: [
        {"Mobile", 3},
        {"Dart", 3},
        {"Flutter", 4},
        {"Firebase", 3},
        {"Android", 2},
        {"iOS", 2},
        {"REST API", 2},
        {"Git", 3}
      ]
    },
    %{
      key: "qa_automation",
      name: "QA Automation Engineer",
      keywords: ~w(qa test tests testing automation quality e2e),
      skills: [
        {"QA", 4},
        {"Automation Testing", 4},
        {"Playwright", 3},
        {"Cypress", 3},
        {"Selenium", 2},
        {"Postman", 3},
        {"JavaScript", 3},
        {"GitHub Actions", 2}
      ]
    }
  ]

  @resolved Enum.map(@templates, fn template ->
              skills =
                Enum.map(template.skills, fn {name, level} ->
                  case Skills.find_by_name(name) do
                    nil -> raise CompileError, description: "template #{template.key}: unknown skill #{inspect(name)}"
                    skill -> %{skill_id: skill.id, target_level: level}
                  end
                end)

              %{template | skills: skills}
            end)

  @by_key Map.new(@resolved, &{&1.key, &1})

  @type t :: %{
          key: String.t(),
          name: String.t(),
          keywords: [String.t()],
          skills: [%{skill_id: pos_integer(), target_level: 1..5}]
        }

  @doc "All templates, in display order."
  @spec all() :: [t()]
  def all, do: @resolved

  @doc "Fetches a template by key."
  @spec get(String.t()) :: t() | nil
  def get(key), do: Map.get(@by_key, key)

  @doc """
  Picks the template whose keywords best match free-text goal, or `nil` when
  nothing matches. This is the offline stand-in for the LLM goal interpreter.
  """
  @spec best_match(String.t() | nil) :: t() | nil
  def best_match(nil), do: nil

  def best_match(goal_text) do
    words = goal_text |> String.downcase() |> String.split(~r/[^\w\-\+\.#]+/u, trim: true) |> MapSet.new()

    @resolved
    |> Enum.map(&{&1, Enum.count(&1.keywords, fn keyword -> keyword in words end)})
    |> Enum.filter(fn {_template, score} -> score > 0 end)
    |> Enum.max_by(fn {_template, score} -> score end, fn -> nil end)
    |> case do
      nil -> nil
      {template, _score} -> template
    end
  end
end
