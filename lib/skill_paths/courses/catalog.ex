defmodule SkillPaths.Courses.Catalog do
  @moduledoc """
  Hand-picked free video courses, used when no AI is available or the AI's
  suggestions don't survive the link check. Every entry was checked against
  YouTube's oEmbed endpoint when it was added (exists, embeddable, and the
  title matches the skill); candidates that pointed at the wrong video or
  had embedding turned off were left out.
  """

  alias SkillPaths.Courses.Item
  alias SkillPaths.Courses.Links

  # Skill name => [{video id, title, channel}]
  @videos %{
    "Python" => [
      {"rfscVS0vtbw", "Learn Python - Full Course for Beginners", "freeCodeCamp.org"},
      {"kqtD5dpn9C8", "Python for Beginners - Learn Coding with Python in 1 Hour", "Programming with Mosh"}
    ],
    "JavaScript" => [
      {"PkZNo7MFNFg", "Learn JavaScript - Full Course for Beginners", "freeCodeCamp.org"},
      {"W6NZfCO5SIk", "JavaScript Course for Beginners – Your First Step to Web Development", "Programming with Mosh"}
    ],
    "TypeScript" => [{"BwuLxPH8IDs", "TypeScript Course for Beginners - Learn TypeScript from Scratch!", "Academind"}],
    "Docker" => [
      {"3c-iBn73dDE", "Docker Tutorial for Beginners [FULL COURSE in 3 Hours]", "TechWorld with Nana"},
      {"fqMOX6JJhGo", "Docker Tutorial for Beginners - A Full DevOps Course", "freeCodeCamp.org"}
    ],
    "Kubernetes" => [{"X48VuDVv0do", "Kubernetes Tutorial for Beginners [FULL COURSE in 4 Hours]", "TechWorld with Nana"}],
    "Git" => [{"RGOj5yH7evk", "Git and GitHub for Beginners - Crash Course", "freeCodeCamp.org"}],
    "GitHub Actions" => [
      {"R8_veQiYBjI", "GitHub Actions Tutorial - Basic Concepts and CI/CD Pipeline with Docker", "TechWorld with Nana"}
    ],
    "GitLab" => [{"qP8kir2GUgo", "GitLab CI CD Tutorial for Beginners [Crash Course]", "TechWorld with Nana"}],
    "React.js" => [
      {"bMknfKXIFA8", "React Course - Beginner's Tutorial for React JavaScript Library", "freeCodeCamp.org"},
      {"SqcY0GlETPk", "React Tutorial for Beginners", "Programming with Mosh"}
    ],
    "React Native" => [
      {"0-S5a0eXPoc", "React Native Tutorial for Beginners - Build a React Native App", "Programming with Mosh"}
    ],
    "Vue.js" => [{"FXpIoQ_rT_c", "Vue.js Course for Beginners", "freeCodeCamp.org"}],
    "Angular" => [{"k5E2AVpwsko", "Angular Tutorial for Beginners: Learn Angular & TypeScript", "Programming with Mosh"}],
    "Tailwind" => [{"ft30zcMlFao", "Learn Tailwind CSS – Course for Beginners", "freeCodeCamp.org"}],
    "Bootstrap" => [{"-qfEOE4vtxE", "Bootstrap CSS Framework - Full Course for Beginners", "freeCodeCamp.org"}],
    "Node.js" => [{"Oe421EPjeBE", "Node.js and Express.js - Full Course", "freeCodeCamp.org"}],
    "Express.js" => [{"SccSCuHhOw0", "Learn Express JS In 35 Minutes", "Web Dev Simplified"}],
    "SQL" => [{"HXV3zeQKqGY", "SQL Tutorial - Full Database Course for Beginners", "freeCodeCamp.org"}],
    "MySQL" => [{"7S_tz1z_5bA", "SQL Course for Beginners [Full Course]", "Programming with Mosh"}],
    "PostgreSQL" => [{"qw--VYLpxG4", "Learn PostgreSQL Tutorial - Full Course for Beginners", "freeCodeCamp.org"}],
    "SQLite" => [{"byHcYRpMgI4", "SQLite Databases With Python - Full Course", "freeCodeCamp.org"}],
    "NoSQL" => [{"xh4gy1lbL2k", "NoSQL Database Tutorial – Full Course for Beginners", "freeCodeCamp.org"}],
    "MongoDB" => [{"ofme2o29ngU", "MongoDB Crash Course", "Web Dev Simplified"}],
    "Redis" => [{"jgpVdJB2sKQ", "Redis Crash Course", "Web Dev Simplified"}],
    "GraphQL" => [{"ed8SzALpx1Q", "GraphQL Full Course - Novice to Expert", "freeCodeCamp.org"}],
    "API" => [{"GZvSYJDk-us", "APIs for Beginners - How to use an API (Full Course / Tutorial)", "freeCodeCamp.org"}],
    "FastAPI" => [{"0sOvCWFmrtA", "Python API Development - Comprehensive Course for Beginners", "freeCodeCamp.org"}],
    "Django" => [{"F5mRW0jo-U4", "Python Django Web Framework - Full Course for Beginners", "freeCodeCamp.org"}],
    "Flask" => [{"Qr4QMBUPxWo", "Flask Course - Python Web Application Development", "freeCodeCamp.org"}],
    "JWT" => [{"7Q17ubqLfaM", "What Is JWT and Why Should You Use JWT", "Web Dev Simplified"}],
    "Postman" => [{"VywxIQ2ZXw4", "Postman Beginner's Course - API Testing", "freeCodeCamp.org"}],
    "Java" => [{"grEKMHGYyns", "Learn Java 8 - Full Tutorial for Beginners", "freeCodeCamp.org"}],
    "Spring Boot" => [{"9SGDpanrc8U", "Spring Boot Tutorial | Full Course", "Amigoscode"}],
    "C#" => [{"GhQdlIFylQ8", "C# Tutorial - Full Course for Beginners", "freeCodeCamp.org"}],
    "C++" => [{"vLnPwxZdW4Y", "C++ Tutorial for Beginners - Full Course", "freeCodeCamp.org"}],
    "PHP" => [{"OK_JCtrrv-c", "PHP Programming Language Tutorial - Full Course", "freeCodeCamp.org"}],
    "Laravel" => [{"ImtZ5yENzgE", "Laravel PHP Framework Tutorial - Full Course for Beginners", "freeCodeCamp.org"}],
    "Kotlin" => [{"F9UC9DY-vIU", "Kotlin Course - Tutorial for Beginners", "freeCodeCamp.org"}],
    "Android" => [{"fis26HvvDII", "Android Development for Beginners - Full Course", "freeCodeCamp.org"}],
    "iOS" => [{"comQ1-x2a1Q", "Swift Tutorial - Full Course for Beginners", "freeCodeCamp.org"}],
    "Dart" => [{"Ej_Pcr4uC2Q", "Dart Programming Tutorial - Full Course", "freeCodeCamp.org"}],
    "Flutter" => [
      {"VPvVD8t02U8", "Flutter Course for Beginners – 37-hour Cross Platform App Development", "freeCodeCamp.org"}
    ],
    "Linux" => [{"sWbUDq4S6Y8", "Introduction to Linux – Full Course for Beginners", "freeCodeCamp.org"}],
    "Bash" => [{"tK9Oc6AEnR4", "Bash Scripting Tutorial for Beginners", "freeCodeCamp.org"}],
    "Terraform" => [
      {"7xngnjfIlK4", "Complete Terraform Course - From BEGINNER to PRO!", "DevOps Directive"},
      {"SLB_c_ayRMo", "Terraform Course - Automate your AWS cloud infrastructure", "freeCodeCamp.org"}
    ],
    "Azure" => [{"NKEFWyqJ5XA", "Microsoft Azure Fundamentals Certification Course (AZ-900)", "freeCodeCamp.org"}],
    "Microservices" => [{"lL_j7ilk7rc", "Microservices Explained in 5 Minutes", "5 Minutes Tech"}],
    "Machine Learning" => [{"i_LwzRVP7bg", "Machine Learning for Everybody – Full Course", "freeCodeCamp.org"}],
    "AI Engineering" => [{"7xTGNNLPyMI", "Deep Dive into LLMs like ChatGPT", "Andrej Karpathy"}],
    "Prompt Engineering" => [
      {"_ZvnD73m40o", "Prompt Engineering Tutorial – Master ChatGPT and LLM Responses", "freeCodeCamp.org"}
    ],
    "RAG" => [
      {"sVcwVQRHIc8", "Learn RAG From Scratch – Python AI Tutorial from a LangChain Engineer", "freeCodeCamp.org"}
    ],
    "LangChain" => [{"lG7Uxts9SXs", "LangChain Crash Course for Beginners", "freeCodeCamp.org"}],
    "Pandas" => [{"vmEHCJofslg", "Complete Python Pandas Data Science Tutorial!", "Keith Galli"}],
    "NumPy" => [{"GB9ByFAIAH4", "Complete Python NumPy Tutorial", "Keith Galli"}],
    "Tableau" => [{"aHaOIvR00So", "Tableau Full Course - Learn Tableau in 6 Hours", "edureka!"}],
    "Selenium" => [
      {"j7VZsCCnptM", "Selenium Course for Beginners - Web Scraping Bots, Browser Automation, Testing",
       "freeCodeCamp.org"}
    ],
    "Cypress" => [{"u8vMu7viCm8", "Testing JavaScript with Cypress – Full Course", "freeCodeCamp.org"}],
    "Design" => [{"c9Wg6Cb_YlU", "UI / UX Design Tutorial – Wireframe, Mockup & Design in Figma", "freeCodeCamp.org"}]
  }

  @doc "Catalog videos for a skill (by graph name), as slides."
  @spec videos(String.t()) :: [Item.t()]
  def videos(skill_name) do
    for {id, title, channel} <- Map.get(@videos, skill_name, []) do
      %Item{
        kind: :video,
        youtube_id: id,
        title: title,
        provider: channel,
        url: Links.watch_url(:video, id),
        thumbnail_url: Links.thumbnail_url(id),
        note: "Hand-picked free course"
      }
    end
  end

  @doc "Skill names with catalog entries, for tests."
  def skill_names, do: Map.keys(@videos)
end
