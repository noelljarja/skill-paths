# Research subagent: Perplexity Agent API

## User (2026-12-04 19:46)

Read these pages and tell me EXACTLY how to call the Perplexity Agent API (the replacement for Sonar chat completions) with plain HTTP (no SDK):
1. https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/overview
2. https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/SKILL.md

I need, quoted verbatim from the docs where possible:
- The full URL and HTTP method (e.g. POST https://api.perplexity.ai/v1/agent ?) and auth header format.
- The JSON request body: field names for the model/preset (e.g. "model", "preset", "effort"), how to pass a system prompt/instructions and the user message ("input" as a string or array of messages? role names?), and any temperature/max tokens fields.
- A complete example request body and a complete example response body.
- Exactly where the answer text is in the response (e.g. output[].type == "message" -> content[].text ?).
- Which model id or preset is the cheapest/fastest replacement for "sonar".
- Whether the old /chat/completions endpoint still works after Sept 27 2026.
Answer concisely with the exact JSON shapes.

**Tool: WebFetch**

~~~~
url: https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/overview
prompt: Extract verbatim: the Agent API endpoint URL and HTTP method, auth header format, the full JSON request body field names (model/preset, effort, instructions, input format, role names, temperature, max tokens), a complete example request, a complete example response, where the answer text lives in the response, the cheapest/fastest model or preset recommended as the replacement for "sonar", and whether /chat/completions still works after September 27, 2026 (quote any date/deprecation language exactly).
~~~~

Result:

~~~~
Fetched https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/overview from a non-preapproved source (HTTP 200 OK, text/markdown, 9957 characters).
<fetched-web-content>
> ## Documentation Index
> Fetch the complete documentation index at: https://docs.perplexity.ai/llms.txt
> Use this file to discover all available pages before exploring further.

# Migrate from Sonar to the Agent API

> The Agent API represents a major upgrade of Sonar Chat Completions, bringing added configuration and 
... [9657 more characters]
~~~~

**Tool: WebFetch**

~~~~
url: https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/SKILL.md
prompt: Extract verbatim: the Agent API endpoint URL and HTTP method, auth header, the full JSON request body field names (model/preset, effort, instructions/system prompt, input format including role names, temperature, max tokens), any complete example request and response bodies, where the answer text lives in the response, which model/preset/effort is recommended as the cheapest/fastest replacement for "sonar", and any statement about whether /chat/completions works after September 27, 2026.
~~~~

**Tool: WebFetch**

~~~~
url: https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/how-to.md
prompt: Extract verbatim: the endpoint URL and HTTP method, auth header format, the full JSON request body field names (model or preset, effort, instructions/system prompt, input as string or array of messages, role names, temperature, max_tokens or similar), a complete example request body, a complete example response body, where the answer text lives in the response (output array item types), and any parameters that were removed or renamed vs Sonar (temperature, max_tokens, search_domain_filter, etc.).
~~~~

Result:

~~~~
Fetched https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/how-to.md from a non-preapproved source (HTTP 200 OK, text/markdown, 29894 characters).
<fetched-web-content>
> ## Documentation Index
> Fetch the complete documentation index at: https://docs.perplexity.ai/llms.txt
> Use this file to discover all available pages before exploring further.

# How to migrate from Sonar

> Move a Sonar chat completions integration to the Agent API, including requests, responses, search, effort lev
... [29596 more characters]
~~~~

Result:

~~~~
Fetched https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/SKILL.md from a non-preapproved source (HTTP 200 OK, text/html, 22374 characters).
<fetched-web-content>
                                                     api-platform-developers/skills/migrate-sonar-to-agent-api/SKILL.md at main · perplexityai/api-platform-developers · GitHub                                                            

[Skip to content](#start-of-content)   

  

     
... [22110 more characters]
~~~~

**Tool: WebFetch**

~~~~
url: https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/references/models-and-presets.md
prompt: List the exact model slugs and preset names for the Agent API, which one is recommended as the replacement for "sonar" (cheapest/fastest), the request field names for model and preset (e.g. "model", "preset"), and any statements about cost or speed. Quote short phrases verbatim.
~~~~

Result:

~~~~
Fetched https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/references/models-and-presets.md from a non-preapproved source (HTTP 200 OK, text/html, 14291 characters).
<fetched-web-content>
                                                     api-platform-developers/skills/migrate-sonar-to-agent-api/references/models-and-presets.md at main · perplexityai/api-platform-developers · GitHub                                                            

[S
... [14051 more characters]
~~~~

**Claude:** <SUBAGENT_REPORT>
**Sources read** (both fetched 2026-12-04, not preapproved, so quotes are kept short):
- https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/overview
- https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/how-to.md (linked from the overview; I read it because the overview alone lacked request-body detail)
- https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/SKILL.md
- https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/references/models-and-presets.md (linked from SKILL.md)

Not read: `references/request-mapping.md` and `response-and-streaming.md`, which SKILL.md links for the full param table and response schema.

**1. Endpoint, method, auth**
- `POST https://api.perplexity.ai/v1/agent`
- Header: `Authorization: Bearer $PERPLEXITY_API_KEY`, plus `Content-Type: application/json`.
- Discrepancy: the SKILL.md text says the Sonar endpoint is `POST /chat/completions`. The docs' Sonar curl examples use `https://api.perplexity.ai/v1/sonar`. Neither page says which of these was actually served.

**2. Request body**
- `effort` (string): `"fast"`, `"low"`, `"medium"`, `"high"`, or `"xhigh"`. This replaces Sonar's `model`. The docs' Agent API examples use `effort` and do not show a `model` field.
- `preset` (string): the same short names as `effort`. The reference says "Short names `fast | low | medium | high | xhigh` are the canonical preset names". A `preset` field is referenced in the SKILL and in the Python `extra_body` guidance, but the page I read did not show a request example with `preset`.
- `model` (string): a provider-prefixed slug such as `"perplexity/sonar"` or `"openai/gpt-6-luna"`. Used when you need a direct model. Verify slugs first via `GET https://api.perplexity.ai/v1/models` (per the reference). The reference states: "there is NO `perplexity/sonar-pro` slug."
- `instructions` (string): top-level system prompt. The how-to says: "pass the array as `input` instead of `messages`". The example uses `"instructions": "You are a concise research assistant."`. Note: `instructions` alongside a preset replaces the preset's system prompt.
- `input`: either a plain string or an array of items. Array items are `{"type": "message", "role": "system" | "user" | "assistant", "content": "..."}`. Role names are the same as Sonar's `messages` roles.
- `tools`: `[{"type": "web_search"}]`, optionally with `"filters": {"search_domain_filter": [...], "search_recency_filter": "month"}`. The how-to says: "The `fast` effort level enables web search by default." Explicit `web_search` is required when requesting a model directly: "requests that select a model directly must add the tool to search the web."
- `stream` (bool): carries over unchanged.
- Token cap: `max_tokens` is renamed to `max_output_tokens`. The how-to quote: "`max_tokens` is renamed to `max_output_tokens`."
- `temperature` and `top_p`: accepted, but "For GPT-5, o1, and o3 model families... the Agent API silently ignores `temperature` and `top_p`."
- Sonar fields that now cause HTTP 400 if left in the body: the SKILL says "the Agent API rejects ANY unknown or leftover field" with HTTP 400. Strip `messages`, `search_recency_filter`, `search_domain_filter` (move into `tools[].filters`), etc.

**Complete example request body** (composed from the how-to's cURL examples, which were complete):
```json
{
  "effort": "fast",
  "instructions": "You are a concise research assistant.",
  "input": [
    {"type": "message", "role": "user", "content": "What are the latest developments in AI agents?"}
  ]
}
```
Simplest form from the docs: `{"effort": "fast", "input": "What are the latest developments in AI agents?"}`.

**3. Response body**
The docs give only abbreviated examples, shown here with their `// ...` elisions. The full schema is not in the pages I read.
```json
{
  "id": "resp_18690c07-7c56-48fa-85a3-fd22e34df694",
  "created_at": 1784292159,
  "model": "openai/gpt-6-luna",
  "object": "response",
  "output": [
    {
      "results": [
        {"id": 1, "snippet": "...", "title": "...", "url": "https://...", "date": "2026-02-26", "last_updated": "2026-07-12", "source": "web"}
      ],
      "type": "search_results"
    },
    {
      "id": "msg_525b46ea-4e33-400b-add0-6862a48549b9",
      "content": [
        {"text": "The latest developments in AI agents are ... [1][3] ...", "type": "output_text", "annotations": []}
      ],
      "role": "assistant",
      "status": "completed",
      "type": "message"
    }
  ],
  "status": "completed"
}
```

**Where the answer text is**
- SDK convenience: `response.output_text`. The how-to calls it "the drop-in replacement for Sonar's `choices[0].message.content`."
- Raw HTTP: walk `output[]`, select the item with `"type": "message"`, then its `content[]` item with `"type": "output_text"`, and read `.text`.
- Sources: the `output[]` item with `"type": "search_results"`, read from its `results[]` (`id`, `title`, `url`, `date`, `snippet`). Inline citations are `[n]` markers in the text, where `n` matches a result `id`. The top-level `citations` and `search_results` fields from Sonar are gone.
- Status: the SKILL says to "branch on `response.status`". Failed runs return HTTP 200 with `status: "failed"`.

**4. Cheapest or fastest replacement for "sonar"**
- Documented answer: `effort: "fast"`. The overview maps Sonar to `fast`, and the how-to says "`sonar` → `fast`".
- Alternative: `model: "perplexity/sonar"` plus `tools: [{"type": "web_search"}]`. The reference says to use this when the code needs a model-slug contract.
- No page states that `fast` is cheapest or fastest. The reference says: "Output is not byte-identical and pricing differs - A/B compare quality and cost before cutover."

**5. Does `/chat/completions` still work after Sept 27, 2026?**
The overview says: "Sonar Chat Completions support ended on September 27, 2026. Synchronous and streaming requests keep working: they are being reformulated as Agent API requests, rolling out gradually by model. Asynchronous Sonar requests are not reformulated and are no longer supported; move them to background mode."

Today is 2026-12-04, so that date has passed. Sync and streaming Sonar requests are still served but reformulated as Agent API calls, rolled out per model. Async Sonar requests fail. The docs do not say what HTTP status the old endpoint returns. For new code, call `/v1/agent` directly.

**Caveats**
- I did not verify any call against the live API.
- The fetched pages were not preapproved sources, so treat quotes as excerpts and check the live docs before shipping.
</SUBAGENT_REPORT>

**Tool: SubagentHandback**

~~~~
message: Report on Perplexity Agent API migration (pages read 2026-12-04):

Pages read:
- https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/overview
- https://docs.perplexity.ai/docs/agent-api/migrate-from-sonar/how-to.md (linked from the overview)
- https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/SKILL.md
- https://github.com/perplexityai/api-platform-developers/blob/main/skills/migrate-sonar-to-agent-api/references/models-and-presets.md (linked from SKILL.md)

Not read: references/request-mapping.md and references/response-and-streaming.md.

1. Endpoint and auth
- POST https://api.perplexity.ai/v1/agent
- Header: Authorization: Bearer $PERPLEXITY_API_KEY, plus Content-Type: application/json
- Discrepancy: SKILL.md says the Sonar endpoint is POST /chat/completions. The docs' Sonar curl examples use https://api.perplexity.ai/v1/sonar. Neither page says which one is served.

2. Request body
- "effort": "fast" | "low" | "medi
... [3768 more characters]
~~~~

Result:

~~~~
{"success":true,"message":"Report delivered to your caller."}
~~~~
