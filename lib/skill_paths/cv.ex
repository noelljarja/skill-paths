defmodule SkillPaths.CV do
  @moduledoc """
  Starting a profile from a CV: text extraction (`CV.Text`), the offline
  scan (`CV.Scan`), and redaction of contact details before any text is sent
  to an AI provider. The AI reader itself is `SkillPaths.Agent.CVReader`.

  The uploaded file is read once and never stored; only the skills the
  learner confirms are saved.
  """

  alias SkillPaths.CV.Scan
  alias SkillPaths.CV.Text

  @doc "File extensions the upload accepts."
  @spec extensions() :: [String.t()]
  def extensions, do: ~w(.pdf .docx .doc)

  @doc "Plain text of a PDF or Word file, judged by its content, not its name."
  @spec extract_text(Path.t()) :: {:ok, String.t()} | {:error, Text.error()}
  defdelegate extract_text(path), to: Text, as: :extract

  @doc "Offline reading: skills the CV names, with rough levels."
  @spec scan(String.t()) :: Scan.t()
  defdelegate scan(text), to: Scan, as: :read

  @doc """
  Replaces email addresses and phone numbers with placeholders. Best effort:
  it catches the usual formats, which is all an AI needs removed to read
  skills. Date ranges such as "2018 - 2021" are kept.
  """
  @spec redact(String.t()) :: String.t()
  def redact(text) do
    text
    |> String.replace(~r/[\w.+-]+@[\w-]+(?:\.[\w-]+)+/u, "[email]")
    |> then(&Regex.replace(~r/(?<![\w\/.])\+?\(?\d[\d ()\/.-]{6,}\d(?![\w\/])/u, &1, fn match -> phone(match) end))
  end

  # At least 9 digits, and not a span of years like "01/2018 - 12/2021".
  defp phone(match) do
    digits = match |> String.replace(~r/\D/, "") |> String.length()
    years = ~r/(?:19|20)\d\d/ |> Regex.scan(match) |> length()

    if digits >= 9 and not (years >= 2 and match =~ ~r/\d\s*[-–]\s*\d/u), do: "[phone]", else: match
  end

  @doc "What went wrong reading a file, in words for the learner."
  @spec describe_error(Text.error()) :: String.t()
  def describe_error(:unsupported_format), do: "That isn't a PDF or Word file (.pdf, .docx or .doc)."
  def describe_error(:not_word), do: "That zip file isn't a Word document."
  def describe_error(:too_large), do: "The document is too large to read."

  def describe_error(:no_text),
    do: "No text was found in the file. If it's a scanned image, export it as a text PDF or Word file."

  def describe_error(:protected), do: "The PDF doesn't allow copying its text. Export an unprotected copy."
  def describe_error(:unreadable), do: "The file couldn't be read. It may be damaged or password-protected."
  def describe_error(:timeout), do: "Reading the file took too long. Try a smaller file."

  def describe_error({:tool_missing, :pdftotext}),
    do: "Reading PDFs needs pdftotext (Poppler), which isn't installed here. Upload a .docx instead."

  def describe_error({:tool_missing, :antiword}),
    do: "Reading .doc files needs antiword, which isn't installed here. Save the CV as .docx or PDF instead."
end
