# Work log

## About your build

|                                 |                                                                                                                                                                                                        |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Stack you built in              | Elixir 1.20 / Erlang OTP 29, Phoenix 1.8 + LiveView, Ecto + SQLite                                                                                                                                     |
| Interface (API, CLI, UI, other) | Web UI (Phoenix LiveView)                                                                                                                                                                              |
| Coding agent(s) and model(s)    | Claude Code (Claude Opus 5.5, Claude Sonnet 5.5)                                                                                                                                                        |
| LLM used in the agent feature   | Any configured key, free tiers first: Google Gemini, Groq, OpenRouter (`:free` models), local Ollama; then paid: OpenAI (ChatGPT), Anthropic (Claude), xAI Grok, Perplexity. Demoed on the free tiers. |
| Extensions built, if any        | CV import, GitHub import, free courses and videos per step, profile PIN, worldwide remote jobs, support for different LLMs and agents                                                                  |

## Decisions

### D1. Elixir + Phoenix LiveView instead of Rust

- **When:** day 1
- **Area:** architecture
- **Context:** both of my "Far" stacks were allowed (Rust, Elixir). The app needs an interactive UI for five capabilities and an LLM feature that must survive failed calls.
- **Options considered:** Rust (axum + askama + htmx, SQLx); Elixir (Phoenix LiveView, Ecto).
- **Choice:** Elixir with Phoenix LiveView and SQLite.
- **Why:** LiveView gives a stateful, interactive UI with no hand-written JavaScript. OTP (supervised tasks, timeouts, GenServer state) is the idiomatic way to handle slow or failing LLM calls, and judges score that. `mix format` is built in. Rust on Windows needs MSVC build tools and more boilerplate for a 5-day window. Trade-off: the BEAM is a new runtime for me to learn on top of the language.
- **Agent's role:** I asked the agent to pick whichever stack fits best. It recommended Elixir with the reasons above, and I accepted. It installed Erlang/OTP + Elixir via winget (the silent installers skipped PATH, so it added them by hand) and generated the Phoenix project.
- **Commits:** `4bca11b`
- **Looking back:** This approach worked very well

### D2. Enforce formatting at three points: agent, commit, CI

- **When:** day 1
- **Area:** tooling
- **Context:** code formatting was a hard requirement, and most code is written by an agent in a language I'm new to. I can't reliably spot non-idiomatic style by eye yet.
- **Options considered:** plain `mix format` run by hand; `mix format` + Styler (opinionated rewrites: alias ordering, pipe chains, `@moduledoc`) + Credo `--strict`, enforced automatically.
- **Choice:** Styler as a formatter plugin + Credo strict, enforced by (1) a Claude Code PostToolUse hook that formats every `.ex/.exs/.heex` file the agent writes, (2) a versioned git pre-commit hook (`scripts/git-hooks`, installed by `mix setup`), and (3) GitHub Actions CI. `mix precommit` runs everything locally.
- **Why:** idiomatic code is scored, and Styler encodes community conventions I don't know yet. Formatting at write time keeps the agent's diffs clean. Trade-off: Styler rewrote some generated Phoenix files, and Credo strict flagged one generator pattern that I fixed (alias `Phoenix.HTML.Form`).
- **Agent's role:** the agent proposed the three-layer setup and tested the Claude hook against a deliberately badly formatted file. Line endings: it added `.gitattributes` (LF) after git warned about CRLF conversion on Windows.
- **Commits:** `d6067b9`
- **Looking back:** This is something I defined from the beginning to ensure that the structure of the code and commits is fixed from beginning

### D3. SQLite for learner data, skill graph compiled into a module

- **When:** day 1
- **Area:** data
- **Context:** learner data (profiles, targets, paths) must persist. The skill graph is fixed reference data (100 skills, a tree at most 3 deep).
- **Options considered:** Postgres; SQLite; skills as a seeded DB table vs. compiled from `skills.json`.
- **Choice:** SQLite via `ecto_sqlite3`. `SkillPaths.Skills` reads `priv/repo/skills.json` at compile time (`@external_resource`), and `skill_id` columns are validated against it in changesets.
- **Why:** SQLite needs no server, which keeps "run it locally" and the Docker image to one command. A compiled graph means O(1) lookups, no seed drift, and pure gap functions that are testable without a DB. Curated goal templates name skills as text and are resolved at compile time, so a typo breaks the build, not the demo. Trade-off: no FK from `skill_id` to a table; changeset validation covers it.
- **Agent's role:** the agent checked the graph's integrity (no orphans, no cycles, depth ≤ 2) before designing on it, and suggested compiling the graph instead of seeding a table.
- **Commits:** `5455b09`
- **Looking back:** Nothing to add

### D4. Path changes are previewed as a diff and saved as a new version

- **When:** day 1
- **Area:** architecture
- **Context:** "What happens if the path changes?" Goals, targets and self-assessed levels can all change after learning has started.
- **Options considered:** regenerate the path in place; mutate steps one by one; diff, then save a new version.
- **Choice:** `Planner.preview_replan/1` returns a pure diff (`done / kept / changed / added / removed`) before anything is saved. `apply_replan/1` writes path version N+1 that keeps completed steps as history and reuses the content of unchanged steps. Targets the learner added or excluded are never overwritten by template/LLM suggestions.
- **Why:** the learner sees the consequences before accepting them, progress is never lost, and old versions stay inspectable. Gap rules: targets pull in their parent skills at a foundation level (React.js → JavaScript), ordered parents first.
- **Agent's role:** the agent wrote the diff as a pure function with tests for each bucket. Credo flagged `apply_replan` as too complex, and it was refactored into multi-clause `carry_over/3` heads that match on equal levels.
- **Commits:** `5455b09`
- **Looking back:** Nothing to add

### D5. Free-tier providers only, behind one behaviour and one OpenAI-compatible adapter

- **When:** day 1
- **Area:** agent setup
- **Context:** I wanted ChatGPT, Claude, Gemini and Grok, all usable for free. The agent pointed out that the ChatGPT and Claude _apps_ are free but their _APIs_ need paid credits.
- **Options considered:** the four named providers (two need paying); free-only providers; a single provider.
- **Choice:** free-only: Gemini (AI Studio free tier), Groq, OpenRouter (`openrouter/free` router), xAI Grok, local Ollama. A `Provider` behaviour with two adapters: `Gemini` and `OpenAICompatible` (Groq, OpenRouter, xAI and Ollama differ only in base URL, key and model).
- **Why:** anyone can demo or run it at no cost, and adding another OpenAI-style provider is a config entry. Default model ids are overridable by env because free-tier models get retired often. Trade-off: xAI has no standing free tier (credits are promotional), so it's kept but documented as possibly paid.
- **Agent's role:** I corrected my own assumption after the agent flagged it, and chose free-only. The agent web-searched current free-tier models instead of trusting its training data, and picked aliases (`gemini-flash-latest`, `openrouter/free`) that survive model churn.
- **Commits:** `0930dac`
- **Looking back:** Here I firstly decided to focus on free AI agents, since I did not have any paid, but I added them as well, since the ability to change them allows for more available models to be used. Here I could have included all at once from the beginning.

### D6. LLM failure handling: supervised timeouts, validation, circuit breaker, offline fallback

- **When:** day 1
- **Area:** architecture
- **Context:** judges score how the agent feature behaves when an LLM call fails. Free tiers fail often: 429s, timeouts, retired models, and prose instead of JSON.
- **Options considered:** try/rescue around one HTTP call; Req retries only; an OTP-based router with fallback.
- **Choice:** `LLM.Router` calls each provider in a `Task.Supervisor.async_nolink` task with a hard timeout, validates the output (JSON + only skill ids from the graph), and on any failure records it in `LLM.Health` (a GenServer circuit breaker: 429 → rest for retry-after, bad key → 10 min, 3 failures → 1 min) and tries the next provider. If all fail, each agent feature has a deterministic offline answer. Every result carries its attempt trace for the UI. Failures can be _simulated_ per provider from the UI (dev) to demo this live.
- **Why:** the caller (a LiveView) can never crash or hang because of a provider. Hallucinated skills count as failures, not data. The learner always gets an answer and sees why it came from where it did. Trade-off: extra moving parts, so the router has tests for every failure kind.
- **Agent's role:** the agent designed this, wrote tests per failure mode (rate limit, hang, crash, prose, wrong shape, all down, breaker skip), and fixed Credo nesting and Elixir type-checker warnings along the way.
- **Commits:** `0930dac`
- **Looking back:** Nothing to add

### D7. One LiveView per capability, AI calls via `start_async`, human confirms AI output

- **When:** day 1
- **Area:** interface
- **Context:** the demo must show five capabilities, and AI calls take seconds and may fail.
- **Options considered:** one big LiveView with tabs; one LiveView per tab with shared components; a JSON API plus a JS frontend.
- **Choice:** three LiveViews (skills, goal & gap, path) plus an index, with shared function components. An `on_mount` hook (`LLMHooks`) uses `attach_hook` to own the header AI menu (provider choice, live status via PubSub, failure simulation) for every page. AI work runs in `start_async`, so the UI shows a spinner and stays usable. AI output is a _proposal_: suggestions are applied, and steps marked done, only by the learner.
- **Why:** small modules, no hand-written JS, and an AI mistake can't silently change data. Trade-off: a provider preference is app-wide (single-user local app) rather than per user.
- **Agent's role:** the agent built the pages and LiveView tests for the whole flow, and found that SQLite can't run DB tests concurrently ("Database busy"), so DB-backed test modules run with `async: false` and pure ones stay async.
- **Commits:** `e19c365`
- **Looking back:** Nothing to add

### D8. Ship as a Phoenix release in Docker, with no secrets baked in

- **When:** day 1
- **Area:** tooling
- **Context:** native install for development, but it must also run on other machines.
- **Options considered:** dev container running `mix phx.server`; a production release image (`mix phx.gen.release --docker`).
- **Choice:** a release image plus `docker compose` with a SQLite volume, `.env` passed at runtime (`required: false`) and an optional `ollama` profile. Prod config defaults to localhost over HTTP and generates a per-boot `SECRET_KEY_BASE` if none is given, so `docker compose up` needs zero setup. `.dockerignore` excludes `.env` and `*.db`.
- **Why:** a release is small and starts fast, and migrations run on boot. Nobody has to create or commit a secret to try it. Trade-off: without `SECRET_KEY_BASE` set, sessions reset on restart (harmless here).
- **Agent's role:** the agent verified the container end to end: pages served, LiveView websocket accepted from localhost and refused from a foreign origin (101/403), and data kept across a restart.
- **Commits:** `e19c365` (the Dockerfile, compose, release scripts and README went into the D7 commit by mistake, through a broad `git add -A`; this follow-up commit carries the D8 tag instead of rewriting history)
- **Looking back:** I also included the Docker, because it is easily deployed, it can be run immediately without having to install all the requirements.

### D9. Add paid providers (ChatGPT, Claude, Perplexity) behind the free tiers, with a key check

- **When:** day 1
- **Area:** agent setup
- **Context:** I changed my mind on D5: the app should work with _every_ available agent, including ChatGPT, Claude and Perplexity on paid keys, while the demo still runs on free tiers. Whatever key is present and working should carry the request.
- **Options considered:** keep free-only (D5); add paid providers in a flat list; add them as a separate tier tried only after the free ones.
- **Choice:** two new adapters, `Anthropic` (Messages API) and `Perplexity` (Agent API, since its Sonar chat endpoint was retired); OpenAI reuses `OpenAICompatible`, which now sends `temperature` only when configured (GPT-5 models reject it). Each provider has a `tier`; config order puts free before paid, so fallback spends credits last. `Health` remembers whether each provider's last call worked, and a **Check which keys work** button pings every configured provider with `force: true` (past the circuit breaker) so the AI menu shows _Working_ or the reason it failed.
- **Why:** one behaviour made each new provider a small module plus a config entry; the router, breaker and offline fallback needed no changes. Tier ordering keeps a free demo free even when paid keys are present. The key check turns "is my key OK?" from guesswork into one click. Trade-off: more providers means more model ids that can go stale, so every one stays overridable by env.
- **Agent's role:** the agent looked up the current APIs instead of relying on memory, found that Perplexity had retired Sonar for the Agent API and that a failed agent run returns HTTP 200 (so it maps `status: "failed"` to an error), and that the old `gpt-5-mini` default shuts down on 11 Dec 2026, two days after the deadline. All adapters are tested against stubbed HTTP; no real paid key was used.
- **Commits:** the commit tagged `Decision: D9`
- **Looking back:** This could have been done from the D5 directly, but still works either way. I just found it not possible to test, therefore it is untested and relying only on the agent test.

### D10. Start a profile from a CV: AI reading with an offline scan, and a review before saving

- **When:** day 2
- **Area:** agent feature
- **Context:** typing in every skill is the slowest part of creating a profile. I wanted learners to upload a CV (PDF or Word) and have skills filled in, with an offline option that is clearly labelled as less accurate.
- **Options considered:** for PDF text, a hand-written PDF parser, sending the file to a provider that accepts PDFs, or shelling out to `pdftotext`; for `.doc`, a heuristic byte scan or `antiword`. For the flow, saving what the AI finds directly, or showing a review step first.
- **Choice:** `CV.Text` detects the format from magic bytes. It reads `.docx` in-process with OTP's `:zip` (with a size check against zip bombs) and runs `pdftotext -layout` / `antiword` under a time limit (`-layout` because Poppler 26's `-raw` dropped spaces in CI), finding them on the `PATH` or in Git for Windows. The Docker image and CI install both. `Agent.CVReader` uses the existing router, validation (graph ids only) and fallback. `CV.Scan` is the offline reader: names and aliases, whole words, and a level guessed from the list item or clause it appears in. Email addresses and phone numbers are redacted before text is sent. A review step (untick, re-level, edit name and years) comes before `Profiles.create_profile_with_skills/2` saves everything in one insert.
- **Why:** the external tools are mature, and Git for Windows already ships them, so native Windows needs no extra install. A text-based reader keeps one code path for all providers and for the offline scan. The review step keeps the learner in control, as with the other AI features (D7). Trade-off: scanned (image-only) PDFs have no text, so they get a clear message instead of OCR.
- **Agent's role:** the agent found that Git for Windows bundles `pdftotext` and `antiword`, generated a fictional test CV in Word as `.pdf`, `.docx` and `.doc` to test all three readers for real, and caught over-broad offline matches ("Mobile:" phone labels, one "expert" levelling a whole skills line) by testing against that CV.
- **Commits:** the commit tagged `Decision: D10`
- **Looking back:** For each agentic workflow I suggested an offline working path, because the app should not solely rely on agents, but also be able to work independently. The AI is used for more accuracy.

### D11. Free courses and videos per step: the AI suggests, the server checks every link

- **When:** day 2
- **Area:** agent feature
- **Context:** I wanted each learning-path step to offer free courses and videos the learner can follow, shown as a slideshow. The risk: models write YouTube links from memory and invent ids, so a naive version shows broken videos.
- **Options considered:** trust the model's links; a fixed catalog only; real YouTube search (needs a Google API key); model suggestions checked against reality.
- **Choice:** layered. `Agent.CourseFinder` asks the model for search queries and free resources. Videos come from the YouTube Data API when `YOUTUBE_API_KEY` is set. Otherwise the model's videos are kept only if YouTube's keyless oEmbed endpoint confirms them, and title and channel are taken from YouTube. Course pages must be on a free-learning allowlist and answer 2xx, with redirects followed only within the allowlist. A hand-picked catalog and built search links fill the rest. Checks run in `Task.async_stream` with time limits. Results are cached per skill and target level (`course_lists`). The next step loads automatically, other steps on click. Embeds use `youtube-nocookie.com` and load only on play.
- **Why:** this matches how the app treats every LLM answer (D6): validate against something real, and fall back instead of showing garbage. The allowlist both keeps sources free and reputable and means the server never fetches an arbitrary model-written URL. Caching per skill and level keeps free-tier quota low. Trade-off: without a YouTube key, video coverage depends on what the model remembers correctly, which the catalog backs up.
- **Agent's role:** the agent checked 65 candidate catalog videos through oEmbed before including them. Three were wrong: one was a Flutter video instead of a Go course, one was a marketing clip, and one had embedding turned off. On a live Gemini run, three of four suggested videos had invented ids (one was two characters off a real video), and the real one came back with the wrong channel. The agent also found that YouTube answers missing videos with a plain-text "Not Found" labelled as JSON, which broke Req's decoding, so oEmbed bodies are now decoded only on a 200.
- **Commits:** the commit tagged `Decision: D11`
- **Looking back:** Not tried with a real YouTube API key, which should confirm that videos exist. For the offline fallback, I set the agent to put together a catalog of free courses.

### D12. Start a profile from GitHub, with or without AI; LinkedIn left out

- **When:** day 2 · **Area:** agent feature · **Commits:** the commit tagged `Decision: D12`
- **Context:** besides a CV, I wanted people to start a profile from GitHub or LinkedIn by giving their profile link, with the link validated for each site, AI where it helps, and a no-AI path wherever one can work. Options: OAuth sign-in with GitHub and LinkedIn; reading public data from a profile link; scraping LinkedIn profiles; LinkedIn's data export or "Save to PDF" as an upload.
- **Choice:** GitHub only, from the profile link. `Profiles.Links` validates and normalises the link (GitHub's username rules; repo links, GitHub's own pages and other hosts are rejected with a reason), also on the profile page. `GitHub.Client` reads the user, their own repos and language bytes for the 8 newest through the REST API, and manifests (and, for AI, READMEs) from `raw.githubusercontent.com`, concurrently and under time limits. `GitHub.Scan` maps languages, dependencies and topics to graph skills with rough levels capped at 4. `Agent.GitHubReader` gives the model the same data plus READMEs and the no-AI findings, with the CV reader's validation (moved to `Answer.profile_answer/1`) and fallback. The CV page's review step became a shared component. LinkedIn was dropped: its profiles can't be read from a link (bot traffic hits a login wall, "Sign in with LinkedIn" returns only name, email and photo, and scraping breaks its terms), and its "Save to PDF" already works through the CV flow.
- **Why:** GitHub's public data shows real use, needs no key, and works without AI. Manifests come from the raw host so an import costs about ten of the 60 hourly API requests instead of dozens. The cap at 4 keeps the no-AI guess honest about what code can show. An optional `GITHUB_TOKEN` raises the limit and is only ever sent to the API. Trade-off: private work isn't visible, so levels are a starting point the learner adjusts on the review screen.
- **Agent's role:** the agent checked what LinkedIn actually allows before building anything and reported that skills can't be read from a profile link with or without AI. I chose to drop LinkedIn rather than add export uploads, since its PDF already works as a CV. It tried both modes on a well-known public account: no AI in about 5 seconds, Gemini in about 11. That run showed that a share of "0% of recent code" read badly and that topics on many repos deserved more weight, and both were fixed. It wrote stubs for both GitHub hosts so tests never touch the network, including a check that the token goes to the API only.
- **Looking back:** LinkedIn was left out, because it was not allowed to let agents get information from it, so instead of instructing to export the CV from LinkedIn, the user already has the CV button so they can simply import it.

### D13. Optional PIN per profile, enforced on the server, unlock kept in the session

- **When:** day 2 · **Area:** security · **Commits:** the commit tagged `Decision: D13`
- **Context:** the app has no accounts, so anyone using a shared copy (like the public demo link) could open, change or delete any profile. People wanted to be able to keep their profile private with a PIN. Options: full user accounts; hiding locked profiles in the UI only; a PIN checked on the server with the unlock kept in the session; storing the PIN with a fast hash.
- **Choice:** an optional 4–8 digit PIN, stored only as a salted PBKDF2-SHA256 hash (600,000 iterations, OTP's `:crypto`, no new dependency). The profile pages check access in an `on_mount` guard, and the home page hides a locked profile's details and refuses to delete it. Unlocking, setting, changing, removing and locking are plain form posts to one controller, because they write the signed session cookie. The session keeps a fingerprint of the hash, so a new PIN locks out other browsers. Five wrong tries cause a 15-minute pause, and changing or removing the PIN asks for the current one.
- **Why:** this gives privacy without the weight of accounts, and every check runs on the server. With so few possible PINs, the hash alone doesn't stop guessing; the lockout is what does. Trade-off: it protects people sharing one copy of the app from each other, not from someone with access to the server or database.
- **Agent's role:** the agent temporarily removed the guard to prove the tests catch a missing one. A live run then showed that Phoenix's dev request log printed the PIN in plain text and Ecto's debug log printed the hash, so PIN fields are now filtered and those queries aren't logged.
- **Looking back:** Added this pin as a feature, so that users can keep their profile private from others. Maybe they don't want to show everything to others, so they have the option.

### D14. Worldwide remote jobs once the path is finished, matched without AI

- **When:** day 2 · **Area:** product feature · **Commits:** the commit tagged `Decision: D14`
- **Context:** once a learner has finished every step of their path (done, not skipped), I wanted a fourth tab with worldwide remote jobs that fit their skills, found through open APIs, with a large "Join Proxify" button above the results. It had to work without AI, because AI-picked jobs weren't reliable in my tests. Options: AI ranking; one job API; several free APIs with rule-based matching; showing jobs before the path is finished.
- **Choice:** three free, keyless APIs whose terms allow this use and whose data marks worldwide jobs: Remotive (whole feed, `candidate_required_location`), Jobicy (`geo=anywhere`, tagged with the top skills) and Himalayas (`worldwide=true`, empty `locationRestrictions`). They're fetched concurrently under time limits; expired jobs are dropped and duplicates merged. RemoteOK was left out: it requires a followed backlink and its location is free text. Each answer is cached for 6 hours in ETS and shared by all learners; a failed refresh keeps the last good answer. A job's skills come from the CV scanner and the graph's name lookup. `Jobs.Match` scores level (doubled for skills in the title), coverage, just-learned skills and recency, needs a skill in the title or two shared skills, and keeps at most 3 jobs per company. Until the path is finished, the tab shows only progress and skipped steps, with no button and no results.
- **Why:** rule-based matching can say exactly why each job is shown, and it doesn't depend on any AI provider. The cache keeps to Remotive's 4 calls a day and Jobicy's hourly limit however many learners visit. Trade-off: the free feeds are small (Remotive's has about 15 jobs), and keyword matching misses a job that describes a skill without naming it.
- **Agent's role:** the agent read each API's terms before choosing (attribution, rate limits, no signup wall in front of jobs) and ran all three live: 49 worldwide jobs in about 1 second, then 0 ms from the cache. That run showed one company filling the list, hence the per-company cap. A test then caught that `\v` in a PCRE character class also matches newlines, which was flattening job descriptions.
- **Looking back:** Added a feature so after the learning path is finished, user can get some job suggestions, Proxify with my referral is first :') and other options. All are filtered remote worldwide.

## Anything else

Finding course videos can be slow the first time, because every suggested link is checked. Results are cached per skill and level, so next I'd find videos for common skills in advance, and maybe add a RAG system to speed up the results. I could not test paid APIs for their functionality. Another extra feature that would fit for this app would be being able to apply directly via AI for a job, creating cover letter and profile, but this would need a more extensive profile, with extra information, like education, projects etc. I included for this project only the ones which don't go too much out of scope of the requirements.
