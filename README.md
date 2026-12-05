# SkillPaths

Build a learning path in an unfamiliar stack: describe what you know and where you want to go. SkillPaths finds the gap using a skill graph, plans the steps, and keeps the plan honest as you progress. An AI mentor helps when one is available, and a solid offline plan takes over when it isn't.

**Stack:** Elixir 1.20 / Erlang OTP 29 · Phoenix 1.8 with LiveView · Ecto + SQLite · Req.
Built for the "Go beyond your stack" challenge ([CHALLENGE.md](CHALLENGE.md)). Decisions are logged in [.worklog/README.md](.worklog/README.md).

## What it does

| Capability | Where | How |
|---|---|---|
| Skill profile | *1 · Skill profile* tab, or **Start from your CV** / **Start from your GitHub** | Skills with level (1 awareness to 5 expert) and years, plus overall experience, a goal (role, project or new stack) and an optional GitHub link. A CV (PDF, .docx or .doc) or a GitHub account can fill in the skills; you review them before anything is saved. |
| Gap analysis | *2 · Goal & gap* tab | Targets come from the AI goal interpreter, a curated template, or by hand, and can be added, re-levelled or excluded. The gap is computed from `skills.json`: targeted skills pull in the skills they build on (React.js → JavaScript), ordered foundations first. |
| Learning path | *3 · Learning path* tab | One step per gap: level jump, summary, mini-project, resources and an hour estimate. Each open step has a slideshow of free courses and videos that play in the page. |
| Progress check | *3 · Learning path* tab | "Next up" highlight, mark done (raises your skill level), skip or reopen. If your skills or goal change, a diff (added, changed, removed) is shown before saving a new path version. Completed steps are always kept. |
| Remote jobs | *4 · Jobs* tab | Opens once every path step is finished (not skipped): a **Join Proxify** button, then worldwide remote jobs from Remotive, Jobicy and Himalayas, matched to your skills without AI. |
| Agent feature | All tabs | **Goal interpreter** (free-text goal → skills from the graph only), **path enricher** (goal-specific step content), **progress coach** (checks your "what I did" note), **CV reader** (finds skills and levels in an uploaded CV, including ones shown by the work described), **GitHub reader** (skills and levels from public repos and their READMEs), **course finder** (free videos and courses for each step, every link checked). Every AI result shows which provider wrote it, or why it fell back. |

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

## Starting from GitHub

**Start from your GitHub** on the home page takes a GitHub profile link. The link is checked as you type: it must be a profile (`https://github.com/<user>`, with or without `https://` or `www.`), not a repository, a GitHub page such as `/settings`, or another site, and it's saved as `https://github.com/<user>`. The same check applies to the GitHub field on the skill profile page.

The public data is read through GitHub's REST API (the user, their own repos, forks left out, and language byte counts for the 8 most recently pushed) plus dependency manifests from `raw.githubusercontent.com` (`package.json`, `requirements.txt`, `pyproject.toml`, `composer.json`, `pom.xml`, `build.gradle`, `go.mod`, `pubspec.yaml`, only those that fit each repo's languages). Then:

- **Read with AI** (more accurate): the GitHub reader agent also gets README excerpts and the no-AI findings as hints, so it finds skills a project shows without naming them and judges levels from how much and how recently each one is used. Email addresses and phone numbers in the bio are removed first. Same router, validation and fallback as the CV reader.
- **Without AI** (less accurate, and nothing goes to an AI provider): languages, dependencies and topics are mapped to graph skills, plus skills named in descriptions and the bio. Levels are rough: a language in 6+ repos and 30%+ of recent code is 4 (advanced), in 3+ repos or 15%+ of code 3, otherwise 2; a dependency, topic or description mention is 3 on 3+ repos, otherwise 2. Nothing is rated above 4, since code alone can't show expert level. A language that's under 5% of a repo (a stray build script) doesn't count for that repo.

Both end on the same review screen as a CV. No key is needed: without one GitHub allows 60 API requests an hour per address, about six imports. An optional `GITHUB_TOKEN` (no scopes needed) raises that to 5,000; it's only sent to `api.github.com`. LinkedIn isn't supported: it doesn't let other apps read a profile from its link, with or without AI. A LinkedIn profile saved with *Save to PDF* works as a CV.

## Private profiles (PIN)

The app has no accounts, so anyone who can open it sees every profile. To keep one private, set a PIN (4 to 8 digits) under **Privacy** on its skill profile page. After that:

- Someone else who opens the profile, its goal or its path gets a PIN page that shows only the name. On the home page it shows as *Locked with a PIN*, with its goal, skills and delete button hidden. Deleting it by sending the event anyway is refused on the server.
- Once the right PIN is entered, it stays unlocked in that browser until the browser closes, or until you press **Lock** in the profile's header.
- After 5 wrong PINs in a row, every try is refused for 15 minutes, which keeps a 4-digit PIN from being guessed.
- Changing or removing the PIN asks for the current one. A new PIN locks out every other browser that had unlocked the old one.

Only a salted PBKDF2-SHA256 hash is stored (600,000 iterations, OTP's `:crypto`), never the PIN. Neither the PIN nor the hash appears in logs: PIN form fields are filtered from request logs, and the queries that write the hash aren't logged. Unlocking is kept in Phoenix's signed session cookie, so it can't be forged. This is privacy between people sharing one copy of the app, not account security: anyone with access to the server or its database can still read the data.

## Remote jobs (tab 4)

The *4 · Jobs* tab opens once every step of your path is marked **I finished this**. Skipped steps count as unfinished: until then the tab shows how many steps are done and lists the skipped ones, so you can reopen and finish them. Once it opens, it shows a **Join Proxify** button that links to Proxify's talent application, then up to 30 remote jobs open to applicants anywhere, matched to your skills.

Jobs come from three free public APIs, called from the server without a key:

| Source | What's asked | Kept as worldwide |
|---|---|---|
| [Remotive](https://remotive.com) | the whole remote-jobs feed | `candidate_required_location` says Worldwide or Anywhere |
| [Jobicy](https://jobicy.com) | `geo=anywhere`, tagged with your top 5 skills | `jobGeo` says Anywhere; expired jobs dropped |
| [Himalayas](https://himalayas.app) | `worldwide=true`, one search for each of your top 3 skills | no location restrictions; expired jobs dropped |

Searches use the skills your path just taught first, then your strongest ones. Each answer is cached for 6 hours and shared by every learner, which keeps within the sources' limits (Remotive asks for at most 4 calls a day, Jobicy one pass an hour). If a refresh fails, the last good answer is kept. If a source doesn't answer, the page names it and shows the others. Each job links to its own page on the source, and the sources are credited under the list, as their terms ask.

Matching uses no AI, because AI-picked jobs weren't reliable enough in testing. A job's skills are found in its title, tags and description by the same matcher as the CV scan. A job is shown if one of your skills is in its title, or if it shares at least two of your skills. It's ranked by your level in the shared skills (doubled for skills in the title), how much of the job you cover, the skills your path just taught (+3 each) and how recent it is. At most 3 jobs per company are shown. Every card says what matched, what else the job asks for, and which skills you just learned it uses.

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
  profiles.ex          profiles, skill levels, PIN checks and lockout (profiles/pin.ex: hashing)
  goals.ex, goals/     targets, curated templates (resolved at compile time)
  gaps.ex              pure gap analysis
  paths.ex             step drafts, versioned paths
  progress.ex          complete / skip / reopen steps
  planner.ex           build, replan preview (diff) and apply
  llm.ex, llm/         providers, router, circuit breaker, JSON parsing
  cv.ex, cv/           CV text extraction (PDF, .docx, .doc), offline skill scan, redaction
  github.ex, github/   GitHub client (API + raw manifests), language/dependency tables, no-AI scan
  jobs.ex, jobs/       remote job APIs (Remotive, Jobicy, Himalayas), 6-hour cache, no-AI matching
  courses.ex, courses/ course cache, YouTube oEmbed/search, link checks, allowlist, catalog
  agent/               goal interpreter, path enricher, progress coach, CV and GitHub readers, course finder
lib/skill_paths_web/live/
  profile_live/        index, from_cv, from_github (+ shared review step), skills, goal, path, jobs LiveViews
  llm_hooks.ex         AI menu state and events, shared by every page
lib/skill_paths_web/
  profile_access.ex    on_mount guard for PIN-locked profiles; session helpers
  controllers/profile_pin_controller.ex  unlock, set/change/remove PIN, lock (writes the session)
```

## Code style

Formatting is enforced at three points: a Claude Code hook formats every file the agent writes (`.claude/`), a git pre-commit hook blocks unformatted files (`scripts/git-hooks`, installed by `mix setup`), and CI checks it again. `mix format` uses the Styler plugin, and Credo runs in strict mode.
