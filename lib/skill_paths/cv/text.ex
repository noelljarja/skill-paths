defmodule SkillPaths.CV.Text do
  @moduledoc """
  Turns an uploaded CV file into plain text.

  The format is detected from the file's first bytes, not its name:

    * PDF: `pdftotext` (Poppler or xpdf) in `-layout` mode. It's the one mode
      that spaces words and breaks lines the same way across versions:
      Poppler 26's `-raw` drops spaces in Word PDFs ("AlexExample"), and
      xpdf's default mode merges lines. Wide gaps between layout columns
      become line breaks (see `normalize/1`).
    * Word 2007+ (`.docx`): read in-process. It's a zip of XML, so OTP's
      `:zip` is enough.
    * Word 97-2003 (`.doc`): `antiword`.

  Both tools ship with Git for Windows (found automatically) and are
  installed in the Docker image. They run under a time limit, and the
  file is only read, never copied or kept.
  """

  require Record

  Record.defrecordp(:zip_file, Record.extract(:zip_file, from_lib: "stdlib/include/zip.hrl"))
  Record.defrecordp(:file_info, Record.extract(:file_info, from_lib: "kernel/include/file.hrl"))

  @type format :: :pdf | :docx | :doc
  @type tool :: :pdftotext | :antiword
  @type error ::
          :unsupported_format
          | :not_word
          | :too_large
          | :no_text
          | :protected
          | :unreadable
          | :timeout
          | {:tool_missing, tool()}

  @tool_timeout 15_000
  @max_pdf_pages "30"
  @document ~c"word/document.xml"
  # Uncompressed limit for document.xml, so a zip bomb can't exhaust memory.
  @max_xml_bytes 20_000_000

  @doc "Extracts normalised text from the file at `path`."
  @spec extract(Path.t()) :: {:ok, String.t()} | {:error, error()}
  def extract(path) do
    with {:ok, format} <- detect(path),
         {:ok, raw} <- read(format, path) do
      case normalize(raw) do
        "" -> {:error, :no_text}
        text -> {:ok, text}
      end
    end
  end

  @doc "The file's format, judged from its magic bytes."
  @spec detect(Path.t()) :: {:ok, format()} | {:error, :unsupported_format}
  def detect(path) do
    case File.open(path, [:read, :binary], &IO.binread(&1, 8)) do
      {:ok, "%PDF-" <> _} -> {:ok, :pdf}
      {:ok, <<"PK", 3, 4, _::binary>>} -> {:ok, :docx}
      {:ok, <<0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1>>} -> {:ok, :doc}
      _ -> {:error, :unsupported_format}
    end
  end

  @doc """
  Where an external tool is: the `:skill_paths, #{inspect(__MODULE__)}`
  config, the `PATH`, then Git for Windows. `nil` if it isn't installed.
  """
  @spec executable(tool()) :: String.t() | nil
  def executable(tool) when tool in [:pdftotext, :antiword] do
    name = Atom.to_string(tool)

    Keyword.get(Application.get_env(:skill_paths, __MODULE__, []), tool) ||
      System.find_executable(name) || git_for_windows(name)
  end

  defp git_for_windows(name) do
    with {:win32, _} <- :os.type(),
         program_files = System.get_env("ProgramFiles", "C:/Program Files"),
         path = Path.join([program_files, "Git", "mingw64", "bin", name <> ".exe"]),
         true <- File.regular?(path) do
      path
    else
      _ -> nil
    end
  end

  defp read(:pdf, path), do: run(:pdftotext, ["-layout", "-enc", "UTF-8", "-q", "-l", @max_pdf_pages, path, "-"])
  defp read(:doc, path), do: run(:antiword, ["-m", "UTF-8.txt", path])

  defp read(:docx, path) do
    zip = String.to_charlist(path)

    with {:ok, entries} <- :zip.list_dir(zip),
         {:ok, size} <- document_size(entries),
         :ok <- if(size <= @max_xml_bytes, do: :ok, else: {:error, :too_large}),
         {:ok, [{_name, xml}]} <- :zip.unzip(zip, [:memory, file_list: [@document]]) do
      {:ok, docx_text(xml)}
    else
      {:error, reason} when reason in [:not_word, :too_large] -> {:error, reason}
      _ -> {:error, :unreadable}
    end
  end

  defp document_size(entries) do
    Enum.find_value(entries, {:error, :not_word}, fn
      zip_file(name: @document, info: info) -> {:ok, file_info(info, :size)}
      _ -> nil
    end)
  end

  # Paragraphs and line breaks become newlines, tabs stay tabs, other tags go.
  defp docx_text(xml) do
    xml
    |> String.replace(~r"<w:tab\b[^>]*/>", "\t")
    |> String.replace(~r"<w:(?:br|cr)\b[^>]*/>|</w:p>", "\n")
    |> String.replace(~r"<[^>]+>", "")
    |> unescape()
  end

  defp unescape(text) do
    Regex.replace(~r/&(#x[0-9a-fA-F]+|#[0-9]+|lt|gt|quot|apos|amp);/, text, fn _, entity -> entity(entity) end)
  end

  defp entity("lt"), do: "<"
  defp entity("gt"), do: ">"
  defp entity("quot"), do: "\""
  defp entity("apos"), do: "'"
  defp entity("amp"), do: "&"
  defp entity("#x" <> hex), do: codepoint(String.to_integer(hex, 16))
  defp entity("#" <> decimal), do: codepoint(String.to_integer(decimal))

  defp codepoint(cp) when cp in 0x20..0xD7FF or cp in 0xE000..0x10FFFF or cp in [0x09, 0x0A], do: <<cp::utf8>>
  defp codepoint(_cp), do: ""

  defp run(tool, args) do
    case executable(tool) do
      nil -> {:error, {:tool_missing, tool}}
      exe -> exe |> run_with_timeout(args, env(tool, exe)) |> tool_result()
    end
  end

  # Killing the task closes the port, so a stuck tool loses its output pipe
  # and the learner gets an answer instead of a hung page.
  defp run_with_timeout(exe, args, env) do
    task = Task.async(fn -> System.cmd(exe, args, env: env) end)
    Task.yield(task, @tool_timeout) || Task.shutdown(task, :brutal_kill)
  end

  defp tool_result({:ok, {output, 0}}), do: {:ok, output}
  # pdftotext's exit code for "the PDF forbids copying text".
  defp tool_result({:ok, {_output, 3}}), do: {:error, :protected}
  defp tool_result({:ok, {_output, _status}}), do: {:error, :unreadable}
  defp tool_result(nil), do: {:error, :timeout}

  # antiword finds its character maps through ANTIWORDHOME; point it at the
  # copy next to the executable (Git for Windows keeps them in ../share).
  defp env(:antiword, exe) do
    home = Path.expand("../share/antiword", Path.dirname(exe))
    if File.dir?(home) and is_nil(System.get_env("ANTIWORDHOME")), do: [{"ANTIWORDHOME", home}], else: []
  end

  defp env(_tool, _exe), do: []

  @doc """
  Cleans extracted text: valid UTF-8, `\\n` line ends, no control
  characters, single spaces and no blank lines (Poppler's `-layout` puts
  one between every line, xpdf doesn't, so dropping them gives the same
  text from both). A run of three or more spaces (or tabs) becomes a line
  break, so side-by-side columns from `pdftotext -layout` don't run
  together ("Skills      Experience").
  """
  @spec normalize(String.t()) :: String.t()
  def normalize(text) do
    text
    |> String.replace_invalid("")
    |> String.replace(["\r\n", "\r", "\f"], "\n")
    |> String.replace(~r/[\x00-\x08\x0B\x0E-\x1F\x7F]/, "")
    |> String.replace(~r/[^\S\n]{3,}/u, "\n")
    |> String.replace(~r/[^\S\n]+/u, " ")
    |> String.replace(~r/ ?\n ?/, "\n")
    |> String.replace(~r/\n{2,}/, "\n")
    |> String.trim()
  end
end
