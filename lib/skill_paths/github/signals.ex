defmodule SkillPaths.GitHub.Signals do
  @moduledoc """
  Tables that turn what a repo contains into graph skills: GitHub's language
  names, and the dependencies named in package manifests. Every target is a
  graph skill name (checked by a test).
  """

  # GitHub (linguist) language => graph skill.
  @languages %{
    "Blade" => "Laravel",
    "C#" => "C#",
    "C++" => "C++",
    "CSS" => "CSS",
    "Dart" => "Dart",
    "Dockerfile" => "Docker",
    "Go" => "Golang",
    "HCL" => "Terraform",
    "HTML" => "HTML",
    "Java" => "Java",
    "JavaScript" => "JavaScript",
    "Jupyter Notebook" => "Python",
    "Kotlin" => "Kotlin",
    "Less" => "CSS",
    "Objective-C" => "iOS",
    "PHP" => "PHP",
    "PLSQL" => "Oracle",
    "PLpgSQL" => "PostgreSQL",
    "Python" => "Python",
    "SCSS" => "CSS",
    "Sass" => "CSS",
    "Shell" => "Bash",
    "Swift" => "iOS",
    "TSQL" => "MSSQL",
    "TypeScript" => "TypeScript",
    "Vue" => "Vue.js"
  }

  # npm package => graph skills. Scoped packages also match by scope below.
  @npm %{
    "@playwright/test" => ["Playwright"],
    "amqplib" => ["RabbitMQ"],
    "apollo-server" => ["GraphQL"],
    "aws-sdk" => ["AWS"],
    "better-sqlite3" => ["SQLite"],
    "bootstrap" => ["Bootstrap"],
    "cypress" => ["Cypress"],
    "expo" => ["React Native"],
    "express" => ["Express.js", "Node.js"],
    "fastify" => ["Node.js"],
    "firebase" => ["Firebase"],
    "firebase-admin" => ["Firebase"],
    "graphql" => ["GraphQL"],
    "ioredis" => ["Redis"],
    "jest" => ["Jest"],
    "jquery" => ["jQuery"],
    "jose" => ["JWT"],
    "jsonwebtoken" => ["JWT"],
    "koa" => ["Node.js"],
    "langchain" => ["LangChain"],
    "mongodb" => ["MongoDB"],
    "mongoose" => ["MongoDB"],
    "mssql" => ["MSSQL"],
    "mysql" => ["MySQL"],
    "mysql2" => ["MySQL"],
    "next" => ["Next.js", "React.js"],
    "nuxt" => ["Vue.js"],
    "openai" => ["OpenAI API"],
    "oracledb" => ["Oracle"],
    "pg" => ["PostgreSQL"],
    "playwright" => ["Playwright"],
    "react" => ["React.js"],
    "react-native" => ["React Native"],
    "redis" => ["Redis"],
    "selenium-webdriver" => ["Selenium"],
    "sqlite3" => ["SQLite"],
    "tailwindcss" => ["Tailwind"],
    "tedious" => ["MSSQL"],
    "typescript" => ["TypeScript"],
    "vite" => ["Vite"],
    "vue" => ["Vue.js"]
  }

  @npm_scopes %{
    "@angular/" => ["Angular"],
    "@apollo/" => ["GraphQL"],
    "@aws-sdk/client-lambda" => ["AWS Lambda", "AWS"],
    "@aws-sdk/client-s3" => ["AWS S3", "AWS"],
    "@aws-sdk/" => ["AWS"],
    "@azure/" => ["Azure"],
    "@google-cloud/" => ["Google Cloud"],
    "@langchain/" => ["LangChain"],
    "@nestjs/" => ["Nest.js", "Node.js"]
  }

  # PyPI package (lowercase, "_" as "-") => graph skills.
  @pypi %{
    "aio-pika" => ["RabbitMQ"],
    "apache-airflow" => ["Data Engineering"],
    "asyncpg" => ["PostgreSQL"],
    "boto3" => ["AWS"],
    "cx-oracle" => ["Oracle"],
    "django" => ["Django"],
    "djangorestframework" => ["Django", "REST API"],
    "fastapi" => ["FastAPI", "REST API"],
    "firebase-admin" => ["Firebase"],
    "flask" => ["Flask"],
    "graphene" => ["GraphQL"],
    "keras" => ["Machine Learning"],
    "langchain" => ["LangChain"],
    "matplotlib" => ["Data Analytics"],
    "motor" => ["MongoDB"],
    "mysql-connector-python" => ["MySQL"],
    "mysqlclient" => ["MySQL"],
    "numpy" => ["NumPy"],
    "openai" => ["OpenAI API"],
    "oracledb" => ["Oracle"],
    "pandas" => ["Pandas"],
    "pika" => ["RabbitMQ"],
    "playwright" => ["Playwright"],
    "plotly" => ["Data Analytics"],
    "psycopg" => ["PostgreSQL"],
    "psycopg2" => ["PostgreSQL"],
    "psycopg2-binary" => ["PostgreSQL"],
    "pyjwt" => ["JWT"],
    "pymongo" => ["MongoDB"],
    "pymysql" => ["MySQL"],
    "pyspark" => ["Data Engineering"],
    "pytest-playwright" => ["Playwright"],
    "redis" => ["Redis"],
    "scikit-learn" => ["Machine Learning"],
    "seaborn" => ["Data Analytics"],
    "selenium" => ["Selenium"],
    "sqlalchemy" => ["SQL"],
    "strawberry-graphql" => ["GraphQL"],
    "tensorflow" => ["Machine Learning"],
    "torch" => ["Machine Learning"],
    "xgboost" => ["Machine Learning"]
  }

  @pypi_prefixes %{"azure-" => ["Azure"], "google-cloud-" => ["Google Cloud"], "langchain-" => ["LangChain"]}

  # Composer package => graph skills.
  @composer %{
    "aws/aws-sdk-php" => ["AWS"],
    "firebase/php-jwt" => ["JWT"],
    "mongodb/mongodb" => ["MongoDB"],
    "php-amqplib/php-amqplib" => ["RabbitMQ"],
    "predis/predis" => ["Redis"]
  }

  @composer_prefixes %{"laravel/" => ["Laravel"]}

  # Text manifests (Maven, Gradle, Go modules, pubspec): a term in the file
  # => graph skills. Terms are dependency coordinates, matched as substrings.
  @jvm [
    {"spring-boot", ["Spring Boot"]},
    {"org.postgresql", ["PostgreSQL"]},
    {"mysql-connector", ["MySQL"]},
    {"mongodb", ["MongoDB"]},
    {"jedis", ["Redis"]},
    {"data-redis", ["Redis"]},
    {"amqp", ["RabbitMQ"]},
    {"graphql", ["GraphQL"]},
    {"jjwt", ["JWT"]},
    {"java-jwt", ["JWT"]},
    {"selenium", ["Selenium"]},
    {"playwright", ["Playwright"]},
    {"software.amazon.awssdk", ["AWS"]},
    {"aws-java-sdk", ["AWS"]},
    {"mssql-jdbc", ["MSSQL"]},
    {"ojdbc", ["Oracle"]},
    {"com.android", ["Android"]},
    {"firebase", ["Firebase"]}
  ]

  @go [
    {"go-redis", ["Redis"]},
    {"jackc/pgx", ["PostgreSQL"]},
    {"lib/pq", ["PostgreSQL"]},
    {"go-sql-driver/mysql", ["MySQL"]},
    {"mongo-driver", ["MongoDB"]},
    {"amqp091-go", ["RabbitMQ"]},
    {"streadway/amqp", ["RabbitMQ"]},
    {"aws-sdk-go", ["AWS"]},
    {"golang-jwt", ["JWT"]},
    {"graphql", ["GraphQL"]},
    {"go-sqlite3", ["SQLite"]},
    {"k8s.io/client-go", ["Kubernetes"]}
  ]

  @pubspec [
    {"sdk: flutter", ["Flutter"]},
    {"firebase_core", ["Firebase"]},
    {"sqflite", ["SQLite"]}
  ]

  @doc "The graph skill for a GitHub language name, or `nil`."
  @spec language(String.t()) :: String.t() | nil
  def language(name), do: Map.get(@languages, name)

  @doc "Graph skill names a manifest file shows, from its file name and content."
  @spec manifest(String.t(), String.t()) :: [String.t()]
  def manifest("package.json", content), do: content |> json_keys(~w(dependencies devDependencies)) |> map(&npm/1)
  def manifest("composer.json", content), do: content |> json_keys(~w(require require-dev)) |> map(&composer/1)
  def manifest("requirements.txt", content), do: content |> requirements() |> map(&pypi/1)
  def manifest("pyproject.toml", content), do: content |> pyproject() |> map(&pypi/1)
  def manifest("go.mod", content), do: terms(content, @go)
  def manifest("pubspec.yaml", content), do: terms(content, @pubspec)
  def manifest(jvm, content) when jvm in ["pom.xml", "build.gradle", "build.gradle.kts"], do: terms(content, @jvm)
  def manifest(_file, _content), do: []

  @doc "Every target name in the tables, for tests: each must be a graph skill."
  def targets do
    tables = [@npm, @npm_scopes, @pypi, @pypi_prefixes, @composer, @composer_prefixes]
    lists = [@jvm, @go, @pubspec]

    Enum.uniq(
      Map.values(@languages) ++
        Enum.flat_map(tables, &(&1 |> Map.values() |> List.flatten())) ++
        Enum.flat_map(lists, fn list -> Enum.flat_map(list, &elem(&1, 1)) end)
    )
  end

  defp map(names, fun), do: names |> Enum.flat_map(fun) |> Enum.uniq()

  defp npm(name), do: Map.get(@npm, name) || prefixed(name, @npm_scopes)
  defp composer(name), do: Map.get(@composer, name) || prefixed(name, @composer_prefixes)

  defp pypi(name) do
    name = name |> String.downcase() |> String.replace("_", "-")
    Map.get(@pypi, name) || prefixed(name, @pypi_prefixes)
  end

  # The longest matching prefix wins ("@aws-sdk/client-s3" before "@aws-sdk/").
  defp prefixed(name, prefixes) do
    prefixes
    |> Enum.filter(fn {prefix, _skills} -> String.starts_with?(name, prefix) end)
    |> Enum.max_by(fn {prefix, _skills} -> String.length(prefix) end, fn -> {nil, []} end)
    |> elem(1)
  end

  defp json_keys(content, sections) do
    case Jason.decode(content) do
      {:ok, %{} = json} -> Enum.flat_map(sections, &keys(json[&1]))
      _ -> []
    end
  end

  defp keys(%{} = deps), do: Map.keys(deps)
  defp keys(_deps), do: []

  # "Django>=4.2  # web" => "Django"; options and includes are skipped.
  defp requirements(content) do
    for line <- String.split(content, "\n"),
        [_, name] <- [Regex.run(~r/^\s*([A-Za-z0-9][A-Za-z0-9._-]*)/, line)],
        do: name
  end

  # PEP 621 strings ("fastapi>=0.110") and Poetry keys (fastapi = "^0.110").
  defp pyproject(content) do
    quoted = Regex.scan(~r/["']([A-Za-z0-9][A-Za-z0-9._-]*)\s*(?:\[[^\]]*\])?\s*(?:[<>=~!;]|["'])/, content)
    keys = Regex.scan(~r/^([A-Za-z0-9][A-Za-z0-9._-]*)\s*=\s*["'{]/m, content)
    Enum.map(quoted ++ keys, fn [_, name] -> name end)
  end

  defp terms(content, table) do
    lower = String.downcase(content)

    table
    |> Enum.filter(fn {term, _skills} -> String.contains?(lower, term) end)
    |> Enum.flat_map(&elem(&1, 1))
    |> Enum.uniq()
  end
end
