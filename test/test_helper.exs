# PDF and .doc reading use external tools (pdftotext, antiword). Skip their
# tests where a tool isn't installed; CI and the Docker image have both.
missing_tools = Enum.reject([:pdftotext, :antiword], &SkillPaths.CV.Text.executable/1)

ExUnit.start(exclude: missing_tools)
Ecto.Adapters.SQL.Sandbox.mode(SkillPaths.Repo, :manual)
