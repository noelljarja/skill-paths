defmodule SkillPaths.Courses.YouTube do
  @moduledoc """
  The two YouTube endpoints the course finder uses:

    * oEmbed (no key): proves a video or playlist exists and may be embedded,
      and gives its real title, channel and thumbnail. This is how videos a
      model suggests from memory are checked: invented ids get a 400 or 404,
      videos with embedding turned off a 401.
    * Data API search (optional `YOUTUBE_API_KEY`): real search results, so
      the AI only writes the queries and every video comes from YouTube itself.

  The key goes in the `x-goog-api-key` header, never the URL.
  """

  alias SkillPaths.Courses.HTTP
  alias SkillPaths.Courses.Item
  alias SkillPaths.Courses.Links

  @oembed "https://www.youtube.com/oembed"
  @search "https://www.googleapis.com/youtube/v3/search"

  @type info :: %{title: String.t(), author: String.t() | nil, thumbnail: String.t() | nil}

  @doc "Title, channel and thumbnail of an embeddable video or playlist."
  @spec oembed(:video | :playlist, String.t(), keyword()) ::
          {:ok, info()} | {:error, :not_found | :not_embeddable | :unreachable}
  def oembed(kind, id, opts \\ []) do
    # YouTube labels its plain-text "Not Found" as JSON, so decode only a 200.
    params = [url: Links.watch_url(kind, id), format: "json"]

    case Req.get(HTTP.req(opts), url: @oembed, params: params, decode_body: false) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        case Jason.decode(body) do
          {:ok, %{"title" => title} = info} ->
            {:ok, %{title: title, author: info["author_name"], thumbnail: info["thumbnail_url"]}}

          _ ->
            {:error, :unreachable}
        end

      {:ok, %Req.Response{status: 401}} ->
        {:error, :not_embeddable}

      {:ok, %Req.Response{status: status}} when status in 400..499 ->
        {:error, :not_found}

      _other ->
        {:error, :unreachable}
    end
  end

  @doc "True when a YouTube API key is configured, so `search/2` can run."
  @spec search_available?() :: boolean()
  def search_available?, do: HTTP.youtube_api_key() not in [nil, ""]

  @doc "Embeddable videos for a query, from the YouTube Data API."
  @spec search(String.t(), keyword()) :: {:ok, [Item.t()]} | {:error, :no_key | :rejected | :unreachable}
  def search(query, opts \\ []) do
    if search_available?() do
      params = [
        part: "snippet",
        type: "video",
        q: query,
        maxResults: Keyword.get(opts, :max_results, 3),
        videoEmbeddable: "true",
        safeSearch: "strict"
      ]

      opts
      |> HTTP.req()
      |> Req.get(url: @search, params: params, headers: [{"x-goog-api-key", HTTP.youtube_api_key()}])
      |> search_result()
    else
      {:error, :no_key}
    end
  end

  defp search_result({:ok, %Req.Response{status: 200, body: %{"items" => items}}}),
    do: {:ok, items |> Enum.map(&search_item/1) |> Enum.reject(&is_nil/1)}

  # 400 (bad key), 403 (quota or API not enabled for the key's project)
  defp search_result({:ok, %Req.Response{status: status}}) when status in 400..499, do: {:error, :rejected}
  defp search_result(_other), do: {:error, :unreachable}

  defp search_item(%{"id" => %{"videoId" => id}, "snippet" => snippet}) when is_binary(id) do
    %Item{
      kind: :video,
      youtube_id: id,
      url: Links.watch_url(:video, id),
      title: unescape(snippet["title"] || "Untitled video"),
      provider: unescape(snippet["channelTitle"] || "YouTube"),
      thumbnail_url: get_in(snippet, ["thumbnails", "high", "url"]) || Links.thumbnail_url(id)
    }
  end

  defp search_item(_item), do: nil

  # The Data API HTML-escapes titles ("Beginner&#39;s guide").
  defp unescape(text) do
    text
    |> then(&Regex.replace(~r/&#(\d+);/, &1, fn _, code -> <<String.to_integer(code)::utf8>> end))
    |> String.replace("&quot;", "\"")
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
    |> String.replace("&amp;", "&")
  end
end
