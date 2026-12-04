# SkillPaths

Build a learning path in an unfamiliar stack: describe what you know and where you want to go. SkillPaths finds the gap using a skill graph, plans the steps, and keeps the plan honest as you progress. An AI mentor helps when one is available, and a solid offline plan takes over when it isn't.

**Stack:** Elixir 1.20 / Erlang OTP 29 · Phoenix 1.8 with LiveView · Ecto + SQLite · Req.
Built for the "Go beyond your stack" challenge ([CHALLENGE.md](CHALLENGE.md)). Decisions are logged in [.worklog/README.md](.worklog/README.md).

## What it does

| Capability | Where | How |
|---|---|---|
| Skill profile | *1 · Skill profile* tab, or **Start from your CV** | Skills with level (1 awareness to 5 expert) and years, plus overall experience and a goal (role, project or new stack). A CV (PDF, .docx or .doc) can fill in the name, years and skills; you review them before anything is saved. |
| Gap analysis | *2 · Goal & gap* tab | Targets come from the AI goal interpreter, a curated template, or by hand, and can be added, re-levelled or excluded. The gap is computed from `skills.json`: targeted skills pull in the skills they build on (React.js → JavaScript), ordered foundations first. |
| Learning path | *3 · Learning path* tab | One step per gap: level jump, summary, mini-project, resources and an hour estimate. Each open step has a slideshow of free courses and videos that play in the page. |
| Progress check | *3 · Learning path* tab | "Next up" highlight, mark done (raises your skill level), skip or reopen. If your skills or goal change, a diff (added, changed, removed) is shown before saving a new path version. Completed steps are always kept. |
| Agent feature | All tabs | **Goal interpreter** (free-text goal → skills from the graph only), **path enricher** (goal-specific step content), **progress coach** (checks your "what I did" note), **CV reader** (finds skills and levels in an uploaded CV, including ones shown by the work described), **course finder** (free videos and courses for each step, every link checked). Every AI result shows which provider wrote it, or why it fell back. |

### When the LLM fails

Every LLM request goes through `SkillPaths.LLM.Router`:

1. Your preferred provider is tried first, then the other configured ones: free tiers before paid ones, so credits are only spent when no free provider can answer. Whichever key works carries the request.
2. Each call runs in a supervised, unlinked task with a hard timeout. A hung or crashing call never takes the page down.
3. Answers are validated: JSON only, and skill ids must exist in the graph. A hallucinated or rambling answer counts as a failure.
4. A circuit breaker (`SkillPaths.LLM.Health`) rests failing providers: 429 → wait for `retry-after`, bad key → 10 min, 3 failures → 1 min.
5. If every provider fails (or none is configured), each feature answers offline: keyword templates, standard step text, and a heuristic coach. The UI says why, for example *"Offline result, because every AI provider failed: Google Gemini timed out → Groq rate limited (retry in 30s)"*.

To see it live, open the **AI menu** in the header and set *Simulate failure* (timeout, rate limit, bad output, server error) on any provider. **Check which keys work** in the same menu sends every configured provider a tiny request (bypassing the circuit breaker) and marks each one *Working* or shows why it failed.

## Starting from a CV

**Start from your CV** on the home page takes a PDF, `.docx` or `.doc` (up to 5 MB) and offers two ways to read it:

- **Read with AI** (more accurate): the CV reader agent finds skills the CV names *and* skills shown by the work it describes ("built REST services in Flask" means Flask, Python and REST API), and estimates levels from years and seniority. Email addresses and phone numbers are removed before the text is sent. Answers go through the same router, validation and fallback as the other agent features. If every provider fails, the offline scan answers, and the page says so.
- **Offline scan** (less accurate, and nothing leaves the server): finds skills the CV names, by graph name or a common alias ("Postgres", "K8s", "REST APIs"), whole words only. It guesses each level from its own list item or clause ("Python (expert)", "5 years of Java", "basic React").

Either way you get a review screen: edit the name and years, untick wrong skills, adjust levels, then create the profile. The file's type is judged from its first bytes, not its name. It's read once and never stored, and only the skills you confirm are saved.

## Free courses and videos on each step

Every open step on the *Learning path* tab has a slideshow of free resources: YouTube videos and playlists (they play in the page through the privacy-enhanced `youtube-nocookie.com` player, loaded only when you press play), course pages on free-learning sites, and search links. The step you're on gets its list automatically. Other steps have a **Find free courses** button, so AI quota is only spent on demand.

AI models invent plausible-looking YouTube links, so the AI's suggestions are never shown unchecked:

1. The course finder agent writes two YouTube search queries and suggests free courses for the step's skill and level.
2. With a `YOUTUBE_API_KEY` (optional), videos come from **real YouTube searches** for those queries.
3. Videos the AI names are checked through YouTube's **oEmbed** endpoint, which needs no key. Invented ids (404), private videos and videos that can't be embedded (401) are dropped. The title and channel shown come from YouTube, not from the model.
4. Course pages are kept only if they're on an **allowlist of free-learning sites** (freeCodeCamp, MIT OCW, Khan Academy, Microsoft Learn, official docs…) and actually load. Redirects are followed only while they stay on the allowlist, so the server never fetches an arbitrary URL.
5. Hand-picked catalog videos fill any gaps (each was checked the same way when it was added), and search links on YouTube, Class Central and freeCodeCamp always come last.

Checks run concurrently with short time limits, and a slow link is left out. Without any AI, steps 2, 4 and 5 still run on default queries. Lists are cached per skill and target level, so every path that needs, say, Docker at level 2 reuses the same checked list. **Search again** refreshes it.

To turn on real YouTube search, enable *YouTube Data API v3* for a Google Cloud project (the free quota allows about 100 searches a day), create an API key, and set `YOUTUBE_API_KEY` in `.env`.

## LLM providers

All are optional. Add any keys you have to `.env` (copy [.env.example](.env.example)). The fallback order is the order of these tables.

**Free tiers** (enough for a demo):

| Provider | Env var | Get a key | Default model (`*_MODEL` to change) |
|---|---|---|---|
| Google Gemini | `GEMINI_API_KEY` | [aistudio.google.com/apikey](https://aistudio.google.com/apikey) (free tier) | `gemini-flash-latest` |
| Groq | `GROQ_API_KEY` | [console.groq.com/keys](https://console.groq.com/keys) (free tier) | `openai/gpt-oss-120b` |
| OpenRouter | `OPENROUTER_API_KEY` | [openrouter.ai/keys](https://openrouter.ai/keys) (free models, ~50 req/day) | `openrouter/free` |
| Ollama (local) | `OLLAMA_URL` | [ollama.com](https://ollama.com): free, runs on your machine | `llama3.2` |

**Paid** (need API credits; a ChatGPT Plus, Claude Pro or Perplexity Pro subscription does not include API access):

| Provider | Env var | Get a key | Default model (`*_MODEL` to change) |
|---|---|---|---|
| OpenAI (ChatGPT) | `OPENAI_API_KEY` | [platform.openai.com/api-keys](https://platform.openai.com/api-keys) | `gpt-5.6-terra` |
| Anthropic (Claude) | `ANTHROPIC_API_KEY` | [console.anthropic.com](https://console.anthropic.com/settings/keys) | `claude-haiku-5-5` |
| xAI Grok | `XAI_API_KEY` | [console.x.ai](https://console.x.ai) (free credits are promotional, not guaranteed) | `grok-4.7` |
| Perplexity | `PERPLEXITY_API_KEY` | [perplexity.ai/account/api/keys](https://www.perplexity.ai/account/api/keys) | `perplexity/sonar` |

How each is called:

- Groq, OpenRouter, Ollama, OpenAI and xAI share one OpenAI-compatible adapter (`/chat/completions`). OpenAI gets no `temperature`, because its GPT-5 models only accept the default.
- Gemini uses `generateContent` with JSON mode; the key goes in a header, never the URL.
- Anthropic uses the Messages API (`x-api-key`, `anthropic-version`, top-level `system`).
- Perplexity uses its Agent API (`/v1/agent`, `instructions` + `input`), which replaced the retired Sonar chat endpoint. A run reported as `failed` counts as an error even though the HTTP status is 200.

Model names change often, so if a default is retired, set the matching `*_MODEL` variable. Each provider has `LLM_TIMEOUT_MS` (default 30 s) to answer before the next one is tried.

Every adapter is tested against stubbed HTTP (`Req.Test`): request shape, auth headers, 401/429/5xx, timeouts and empty or failed answers. Use **Check which keys work** to confirm a real key end to end.

Keys are read from the environment only (`config/runtime.exs`). They are never stored in the database, never logged, and hidden from `inspect` output.

## Run it locally (native, for development)

**Requirements:** Erlang/OTP 27+ and Elixir 1.18+ (developed on OTP 29 / Elixir 1.20). Git.

- **Windows:** `winget install -e --id Erlang.ErlangOTP` and `winget install -e --id Elixir.Elixir`, then make sure `C:\Program Files\Erlang OTP\bin` and `C:\Program Files\Elixir\bin` are on your `PATH` (the silent installers may skip this).
- **macOS:** `brew install elixir`
- **Linux:** see [elixir-lang.org/install](https://elixir-lang.org/install.html), or use [asdf](https://asdf-vm.com)/[mise](https://mise.jdx.dev).

```sh
git clone <this repo> && cd skill-paths
mix local.hex --force
mix setup              # deps, git hooks, database, assets
cp .env.example .env   # optional: add any free LLM key
mix phx.server         # http://localhost:4000
```

In development, `.env` is read automatically, so there's no need to export variables.

**Reading CVs:** `.docx` files are read in-process. PDFs need `pdftotext` and old `.doc` files need `antiword`. Both come with Git for Windows and are found automatically there. On macOS run `brew install poppler antiword`, on Debian/Ubuntu `apt install poppler-utils antiword`. The Docker image includes both. Without them, the app says which tool is missing and suggests uploading a `.docx` instead.

**Checks:** `mix precommit` runs compile (warnings as errors), format check, Credo strict and the tests. `mix test` runs the tests alone. No real LLM is called in tests: adapters are tested with `Req.Test` stubs.

## Run it in a container (any machine with Docker)

```sh
cp .env.example .env        # optional: add keys (the file may also stay absent)
docker compose up --build   # http://localhost:4000
```

- Data lives in the `skill_paths_data` volume and survives rebuilds. `docker compose down -v` deletes it.
- Migrations run automatically on start.
- Local Ollama in Docker: `docker compose --profile ollama up -d`, then `docker compose exec ollama ollama pull llama3.2`, and set `OLLAMA_URL=http://ollama:11434` in `.env`. For an Ollama running on the host instead, use `OLLAMA_URL=http://host.docker.internal:11434`.
- Optional: `SECRET_KEY_BASE` (e.g. `openssl rand -base64 48`) keeps sessions across restarts. Without it a random one is used per run.
- Failure simulation in the AI menu is on by default in compose. Set `LLM_ALLOW_SIMULATION=false` to hide it.

Without Compose: `docker build -t skill-paths . && docker run -p 4000:4000 --env-file .env -v skill_paths_data:/data skill-paths`.

## Project layout

```
lib/skill_paths/
  skills.ex            skill graph, compiled from priv/repo/skills.json
  profiles.ex          profiles and skill levels
  goals.ex, goals/     targets, curated templates (resolved at compile time)
  gaps.ex              pure gap analysis
  paths.ex             step drafts, versioned paths
  progress.ex          complete / skip / reopen steps
  planner.ex           build, replan preview (diff) and apply
  llm.ex, llm/         providers, router, circuit breaker, JSON parsing
  cv.ex, cv/           CV text extraction (PDF, .docx, .doc), offline skill scan, redaction
  courses.ex, courses/ course cache, YouTube oEmbed/search, link checks, allowlist, catalog
  agent/               goal interpreter, path enricher, progress coach, CV reader, course finder
lib/skill_paths_web/live/
  profile_live/        index, from_cv, skills, goal, path LiveViews
  llm_hooks.ex         AI menu state and events, shared by every page
```

## Code style

Formatting is enforced at three points: a Claude Code hook formats every file the agent writes (`.claude/`), a git pre-commit hook blocks unformatted files (`scripts/git-hooks`, installed by `mix setup`), and CI checks it again. `mix format` uses the Styler plugin, and Credo runs in strict mode.
