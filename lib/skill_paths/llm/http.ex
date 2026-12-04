defmodule SkillPaths.LLM.HTTP do
  @moduledoc """
  Shared HTTP handling for adapters: one Req call with sane retries, and
  responses mapped to `SkillPaths.LLM.Provider.error()`.

  Retries cover brief server hiccups (5xx, dropped connections) only. A 429
  is *not* retried here: on a free tier the wait is often minutes, so the
  router moves on to the next provider and the circuit breaker rests this one.
  """

  alias SkillPaths.LLM.Provider
  alias SkillPaths.LLM.ProviderConfig

  @retry_statuses [500, 502, 503, 504]
  @retry_transport [:closed, :econnreset, :econnrefused, :timeout]

  @doc "POSTs JSON and returns the decoded body of a 2xx response."
  @spec post_json(ProviderConfig.t(), String.t(), map(), [{String.t(), String.t()}]) ::
          {:ok, term()} | {:error, Provider.error()}
  def post_json(%ProviderConfig{} = config, url, body, headers) do
    [
      method: :post,
      url: url,
      json: body,
      headers: headers,
      retry: &retry?/2,
      max_retries: 2,
      receive_timeout: 60_000
    ]
    |> Req.request(config.req_options)
    |> classify()
  end

  defp retry?(_request, %Req.Response{status: status}), do: status in @retry_statuses
  defp retry?(_request, %Req.TransportError{reason: reason}), do: reason in @retry_transport
  defp retry?(_request, _other), do: false

  defp classify({:ok, %Req.Response{status: status, body: body}}) when status in 200..299, do: {:ok, body}
  defp classify({:ok, %Req.Response{status: status}}) when status in [401, 403], do: {:error, :unauthorized}

  defp classify({:ok, %Req.Response{status: 429} = response}), do: {:error, {:rate_limited, retry_after(response)}}

  defp classify({:ok, %Req.Response{status: status}}), do: {:error, {:http_error, status}}
  defp classify({:error, %Req.TransportError{reason: :timeout}}), do: {:error, :timeout}
  defp classify({:error, %Req.TransportError{reason: reason}}), do: {:error, {:transport, reason}}

  defp classify({:error, exception}) when is_exception(exception),
    do: {:error, {:transport, Exception.message(exception)}}

  defp retry_after(response) do
    with [value | _] <- Req.Response.get_header(response, "retry-after"),
         {seconds, _rest} <- Integer.parse(value) do
      seconds
    else
      _ -> nil
    end
  end
end
