# Research subagent: remote job APIs

## User (2026-12-05 14:39)

Fetch these pages and report, for each API, concisely: endpoint URL(s) and query params (search, pagination, limits), the JSON response fields per job (especially fields for location/geographic restriction that tell whether a job is open worldwide/anywhere, skills/tags, title, company, URL, salary, published date), rate limits / request guidance, and the attribution/terms requirements (link back, crediting, caching, commercial use, delays).

1. https://himalayas.app/api  (and https://github.com/Himalayas-App/remote-jobs-api if the first lacks detail)
2. https://remotive.com/api-documentation  (Remotive remote jobs API)
3. https://jobicy.com/jobs-rss-feed  (Jobicy remote jobs API docs; also try https://github.com/Jobicy/remote-jobs-api)
4. https://remoteok.com/api  (just the first element: legal notice text) 

Quote exact wording for terms/rate-limit sentences.

**Tool: WebFetch**

~~~~
url: https://himalayas.app/api
prompt: Report the full API documentation: endpoint URL(s), all query params (search, pagination, limits), JSON response fields per job (especially location/geographic restriction fields that indicate worldwide/anywhere, skills/tags, title, company, URL, salary, published date), rate limits and request guidance, and attribution/terms/caching/commercial use/delay requirements. Quote exact wording for terms and rate-limit sentences.
~~~~

**Tool: WebFetch**

~~~~
url: https://remotive.com/api-documentation
prompt: Report the full API documentation: endpoint URL(s), all query params (search, pagination, limits), JSON response fields per job (especially location/geographic restriction fields that indicate worldwide/anywhere, tags/skills, title, company, URL, salary, published date), rate limits and request guidance, and attribution/terms/caching/commercial use/delay requirements. Quote exact wording for terms and rate-limit sentences.
~~~~

**Tool: WebFetch**

~~~~
url: https://jobicy.com/jobs-rss-feed
prompt: Report the full API/feed documentation: endpoint URL(s), all query params (search, pagination, limits, geo/industry/region filters), response format and fields per job (especially location/geographic restriction fields that indicate worldwide/anywhere, tags/skills, title, company, URL, salary, published date), rate limits and request guidance, and attribution/terms/caching/commercial use/delay requirements. Quote exact wording for terms and rate-limit sentences.
~~~~

**Tool: WebFetch**

~~~~
url: https://github.com/Jobicy/remote-jobs-api
prompt: Report the full API documentation: endpoint URL(s), all query params (search, pagination, limits, geo/industry filters), response fields per job (especially location/geographic restriction fields, tags/skills, title, company, URL, salary, published date), rate limits and request guidance, and attribution/terms/caching/commercial use/delay requirements. Quote exact wording for terms and rate-limit sentences.
~~~~

**Tool: WebFetch**

~~~~
url: https://remoteok.com/api
prompt: Return only the first element of the JSON array, specifically its legal notice text (the 'legal' field or equivalent). Quote it exactly.
~~~~

Result:

~~~~
Fetched https://himalayas.app/api from a non-preapproved source (HTTP 200 OK, text/markdown, 12823 characters).
<fetched-web-content>
# Remote Jobs API

Browse all remote jobs with pagination or search by keyword, country, company slug, seniority, employment type, and timezone. Free public JSON API with no key required, plus free API keys for higher rate limits.

Source: https://himalayas.app/api

- [Get a free API key](https://himalayas.app/signup/developer)
- [Manage API keys](https://himalaya
... [12480 more characters]
~~~~

Result:

~~~~
Fetched https://jobicy.com/jobs-rss-feed from a non-preapproved source (HTTP 200 OK, text/html, 47670 characters).
<fetched-web-content>
Remote Jobs API/RSS Feed – Jobicy   

[Jobicy](https://jobicy.com/)

Job title, company or skill 

[Remote Jobs](https://jobicy.com/jobs) [Talent](https://jobicy.com/talent) [Companies](https://jobicy.com/companies) [AI Tools](https://jobicy.com/career-tools) [Salaries](https://jobicy.com/salaries) [Career Advice](https://jobicy.com/blog)

[Post a Job](https://
... [47311 more characters]
~~~~

Result:

~~~~
REDIRECT DETECTED: The URL redirects to a location that was not fetched automatically.

    Original URL: https://remotive.com/api-documentation
    Redirect URL (from the server's Location header — server-supplied, not verified): https://github.com/remotive-io/remote-jobs-api
    Status: 302 Found
~~~~

Result:

~~~~
Fetched https://github.com/Jobicy/remote-jobs-api from a non-preapproved source (HTTP 200 OK, text/html, 40127 characters).
<fetched-web-content>
                                                      GitHub - Jobicy/remote-jobs-api: Public API, MCP server, RSS feeds, widgets and WordPress tools for accessing Jobicy remote jobs. · GitHub                                                         

[Skip to content](#start-of-content)   

  

      

Navigation Menu
---------------

[](/)

[Sign in](
... [39796 more characters]
~~~~

Result:

~~~~
Fetched https://remoteok.com/api from a non-preapproved source (HTTP 200 OK, application/json, 822447 characters, truncated to the first 39960, then a model-extracted summary of the rest; the final 682487 characters were not read — to read on, call WebFetch again with the same url and offset: 139960).
<fetched-web-content>
[{"last_updated":1796480404,"legal":"API Terms of Service: Please link back (with follow, and without nofollow!) to the URL on Remote OK and mention Remote OK as a source, so 
... [40447 more characters]
~~~~

**Tool: WebFetch**

~~~~
url: https://github.com/remotive-io/remote-jobs-api
prompt: Report the full API documentation: endpoint URL(s), all query params (search, category, company_name, limit, etc.), JSON response fields per job (especially any cand_location or location field that indicates worldwide/anywhere, tags, title, company, URL, salary, publication date), rate limits and request guidance, and attribution/terms/caching/commercial use/delay requirements. Quote exact wording for terms, rate-limit, and attribution sentences.
~~~~

Result:

~~~~
Fetched https://github.com/remotive-io/remote-jobs-api from a non-preapproved source (HTTP 200 OK, text/html, 15030 characters).
<fetched-web-content>
                                                      GitHub - remotive-com/remote-jobs-api: Remote Jobs Public API · GitHub                                                         

[Skip to content](#start-of-content)   

  

      

Navigation Menu
---------------

[](/)

[Sign in](/login?return_to=https%3A%2F%2Fgithub.com%2Fremotive-com%2Fremo
... [14704 more characters]
~~~~

**Claude:** ## 1. Himalayas (https://himalayas.app/api)

- **Endpoints:** `GET https://himalayas.app/jobs/api` (browse, full feed), `GET https://himalayas.app/jobs/api/search` (filtered), and `GET https://himalayas.app/jobs/api/companies/:company/jobs/:slug` (single job, returns 200, 410 closed, or 404).
- **Browse params:** `cursor` (preferred; pass back `nextCursor`), `limit` (max 20), `offset` (deprecated, max 10,000).
- **Search params:** `q`, `country`, `worldwide`, `exclude_worldwide`, `ai_training=hide`, `seniority`, `employment_type`, `company` (slug), `timezone`, `sort` (`relevant`, `recent`, `salaryAsc`, `salaryDesc`, `nameAToZ`, `nameZToA`, `jobs`), `page` (1-based). Keep paging until a page returns no jobs, since short pages can occur. Dedupe on `guid`.
- **Job fields:** `title`, `excerpt`, `companyName`, `companySlug`, `companyLogo`, `employmentType`, `locationRestrictions` (optional array of countries), `timezoneRestrictions` (UTC offsets), `categories`, `parentCategories`, `minSalary`, `maxSalary`, `salaryPeriod`, `currency`, `description` (HTML), `pubDate` (Unix seconds, last updated), `expiryDate` (Unix seconds), `applicationLink`, `guid`.
- **Worldwide/geo:** An empty `locationRestrictions` means no country restriction. The docs say a job is open to a country "when locationRestrictions is empty or includes that country", and a country filter "includes worldwide roles open to applicants in that country." No explicit "worldwide" boolean is on the job object.
- **Rate limits:** With a free key, "60 per minute and 10,000 per UTC day" shared across keys. "Requests without a key have lower limits" (no numbers given). Over the limit returns 429 with `Retry-After` when keyed. Also: "Responses are cached for an hour or more, so polling more often gains nothing." The single-job endpoint section says "cached for up to about 15 minutes", which conflicts with that.
- **Terms and attribution** (from the page, which links to https://himalayas.app/terms#api; not fetched):
  - "You can show Himalayas jobs on your own job board, website or app without asking us first."
  - Use `applicationLink` "for every Apply button, unchanged."
  - "Show a visible link to the job on Himalayas or to himalayas.app as the source."
  - Show jobs only on sites you operate; do not pass them to "other job boards, aggregators, Google Jobs or LinkedIn Jobs."
  - "Remove jobs once they expire."
  - No browser calls: the API sends no CORS headers, so call it from a backend.
- The GitHub repo was not needed; the main page had full detail.

## 2. Remotive (https://remotive.com/api-documentation)

The docs URL returned a 302 to `https://github.com/remotive-io/remote-jobs-api`, which served the `remotive-com/remote-jobs-api` README. I followed it because it is the docs' new home.

- **Endpoint:** `GET https://remotive.com/api/remote-jobs`. Categories list: `https://remotive.com/api/remote-jobs/categories`.
- **Params:** `category` (name or slug), `company_name` (partial, case-insensitive), `search` (title and description, partial match), `limit` (default all). There is no page or cursor param; the full active list is returned.
- **Job fields:** `id`, `url`, `title`, `company_name`, `company_logo`, `category`, `job_type` (optional), `publication_date`, `candidate_required_location` (example value "Worldwide"), `salary` (optional, usually a USD yearly range), `description` (HTML). The response also has `0-legal-notice`, `job-count`, and `jobs`.
- **Geo:** Use `candidate_required_location`. Its documented example value is "Worldwide"; the docs describe it as "Geographical restriction for the remote candidate, if any."
- **Rate limits:** "Typically, you only need to GET Remotive job data through this API a couple of times a day (we advise max. 4 times a day)." Also: "excessive requests (more than 2x per minute) will be blocked."
- **Terms and attribution:**
  - "Please link back to the URL found on Remotive AND mention Remotive as a source" (their wording is in bold; the sentence continues "in order to Remotive to get traffic from your listing").
  - "Jobs displayed are delayed by 24 hours."
  - Do not submit Remotive jobs to third-party sites, "including but not limited to: Jooble, Neuvoo, Google Jobs, LinkedIn Jobs."
  - Using listings to collect signups or emails "constitutes a breach of our terms of services."
  - Commercial use is not addressed directly; they note "We offer a private, paid-for API" for more access.
  - Non-compliance: "we'll terminate your API access."

## 3. Jobicy (https://jobicy.com/jobs-rss-feed; also https://github.com/Jobicy/remote-jobs-api)

The docs page is the main source, and the GitHub README matches it.

- **Endpoint:** `GET https://jobicy.com/api/jobs`. Batch status: `GET https://jobicy.com/api/jobs/status?ids=...` (1–100 IDs). Taxonomies: `?get=locations|industries|levels|types`. RSS: `https://jobicy.com/jobs/feed`.
- **Params:** `count` (1–100, default 100), `cursor` (from `nextCursor`, valid 24 hours), `geo` (location slugs, e.g. `usa`, `europe`, `anywhere`), `industry` (category slugs), `tag` (keyword, 2–140 chars, comma = OR), `level` (`director`, `entry-level`, `junior`, `midweight`, `senior`), `type` (`contract`, `full-time`, `internship`, `part-time`), `employer` (companySlug), `order` (`newest`, `match`, `title-az`, `title-za`), `jobId`.
- **Window:** The feed covers the last 7 days, with a three-hour publication delay. "New listings become available after a short delay following publication."
- **Job fields:** `id`, `url` (Jobicy listing URL on public access), `jobTitle`, `companyName`, `companySlug`, `companyLogo`, `jobIndustry`, `jobType`, `jobTypeSlugs`, `jobLevel`, `jobLevelSlugs`, `jobGeo`, `jobExcerpt`, `jobDescription` (HTML), `pubDate`, `expiryDate`, `salaryMin`, `salaryMax`, `salaryCurrency`, `salaryPeriod` (e.g. "yearly"). Response envelope: `jobs`, `jobCount`, `nextCursor`, `hasMore`, `friendlyNotice`.
- **Geo:** `jobGeo` is a string. The docs use `"jobGeo": "Anywhere"` in the example, and the README says it is "Anywhere" for no region restriction. Other values are region labels.
- **Salary:** Optional, and not every job has it.
- **Rate limits:** "The Jobs API rate limit is 30 requests per second per IP address, with a limited burst allowance." Automated sync: "Start a new automated pass no more than once per hour." Also: "Avoid scheduling cron jobs at minute 00 of each hour."
- **Terms and attribution:**
  - Public access: "Clearly credit Jobicy as the original source when displaying listings."
  - "Do not present Jobicy listings as your own original job postings or remove source attribution."
  - Keep apply links on the free API pointing to the original Jobicy job pages.
  - Caching: "You may store, cache, process, and retain Jobicy API data without a fixed retention period." Closed jobs must be clearly marked and excluded from active listings.
  - Commercial use: "Yes! Our free Jobs API can be used in commercial projects." No separate agreement for normal integrations.
  - Paid Commercial API (optional, `Authorization: Bearer`): direct ATS application URLs in `url`, $0.01 per job per key. Commercial access does not require attribution.
  - Referral: the docs suggest appending `?u=YOUR_USER_ID` to job URLs for commission. This is optional.

## 4. RemoteOK (https://remoteok.com/api), first element only

The first element is an object with `last_updated` and `legal`. The `legal` text, verbatim:

> "API Terms of Service: Please link back (with follow, and without nofollow!) to the URL on Remote OK and mention Remote OK as a source, so we get traffic back from your site. If you do not we'll have to suspend API access."

> "Please don't use the Remote OK logo without written permission as it's a registered trademark, please DO use our name Remote OK though."

The summary of the rest of the response said the first element had no `legal` field. That was wrong; the verbatim text shows it does. I did not read beyond the first 40k characters, so I found no rate-limit guidance for this endpoint.

## Notes

- **Geo for filtering:** Himalayas uses `locationRestrictions` (empty = open to all). Remotive uses `candidate_required_location` ("Worldwide"). Jobicy uses `jobGeo` ("Anywhere"). RemoteOK was not read for this.
- **Pagination:** Himalayas and Jobicy use cursor or page pagination with max 20 and max 100 per page. Remotive returns everything in one response, with `limit` only.
- **Links not fetched:** https://himalayas.app/terms#api, https://jobicy.com/api/openapi.json, and https://himalayas.app/docs/openapi.json.

Final URLs read:
- https://himalayas.app/api
- https://github.com/remotive-io/remote-jobs-api (served the remotive-com/remote-jobs-api README)
- https://jobicy.com/jobs-rss-feed
- https://github.com/Jobicy/remote-jobs-api
- https://remoteok.com/api
