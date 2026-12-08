---
name: glen-ecosystem
description: >
  Map of the GLEN ecosystem (glen, glen-harness, glen-charts, glen-template, geo-query,
  geo-query-wasm, geo-workflows, cng-datasets, open-llm-proxy, glen-ops) and which repo a
  problem belongs to. Use before filing, triaging or commenting on an issue about a GLEN map
  app, its data, its chat or its MCP server; when a GLEN app shows a wrong layer, a wrong
  answer, a failed query or a broken chat and you need to know whose bug it is; and when you
  need the current docs or release of one of these repos. Also covers reading the LLM proxy
  and geo-query logs to find out what happened in a chat.
metadata:
  author: boettiger-lab
  version: "1.1"
---

# The GLEN ecosystem and where its issues go

GLEN is a map with an AI data analyst. It is split across a few repos, each with its own
owner and its own `AGENTS.md`. Most problems are seen in an app but belong upstream. File
the issue in the repo where the fix belongs, with the measurement that shows it, and do not
patch around it in the repo you happen to be in.

## How the pieces fit

```
cng-datasets (CLI) ──run by──▶ geo-workflows ──writes──▶ NRP S3: GeoParquet, PMTiles, COG,
                                                         H3 hex parquet + STAC catalog
                                                                   │
                      geo-query (MCP server, DuckDB) ◀──reads──────┤
                      geo-query-wasm (same tools in the browser) ◀─┘
                                     ▲
                                     │ MCP: SQL, catalog and hex-tile tools
glen-harness ──▶ glen ──CDN──▶ app repos (from glen-template) ──/api/llm──▶ open-llm-proxy ──▶ models
 (agent loop)  (map + chat)    config only: layers, prompt, k8s
glen-charts ──CDN──▶ explorer pages (fixed SQL, no LLM unless a chat is added)

glen-ops tracks which app runs which release, rollouts, and fleet monitoring.
```

Apps hold no engine code. They load glen, glen-harness and glen-charts from jsDelivr at a
pinned tag and add configuration: `layers-input.json`, `system-prompt.md`, `index.html` and
`k8s/` manifests.

## The repos

| Repo | What it is | Docs |
|---|---|---|
| [SchmidtDSE/glen](https://github.com/SchmidtDSE/glen) | Core library: MapLibre map, layer panel, chat UI, map tools, plugins (MCP, charts, draw, uploads, hex layers, report). Also the hosted app builder. | [schmidtdse.github.io/glen](https://schmidtdse.github.io/glen/) (configuration reference, deployment, private deployment, upgrade guides); `docs/design/` holds settled decisions |
| [SchmidtDSE/glen-harness](https://github.com/SchmidtDSE/glen-harness) | The agent loop, tool registry, MCP client, model picker list and chat export, in plain ES modules for browser and Node. glen loads it from the CDN. | README |
| [SchmidtDSE/glen-charts](https://github.com/SchmidtDSE/glen-charts) | Library for explorer pages: fixed SQL over H3 parquet rendered as maps, charts and reports, with a precompute CLI. | README, `DESIGN.md`, `example/` |
| [SchmidtDSE/glen-template](https://github.com/SchmidtDSE/glen-template) | "Use this template" scaffold for a new app. Also holds the shared nginx config (`nginx/`, tagged `nginx-vN`). Floats ahead of the fleet on purpose. | its `AGENTS.md` (full `layers-input.json` schema); [schmidtdse.github.io/glen-template](https://schmidtdse.github.io/glen-template/) |
| [SchmidtDSE/geo-query](https://github.com/SchmidtDSE/geo-query) | DuckDB MCP server (`duckdb-geo`): `query` over parquet on S3, H3 guidance, hex tile registration. Its `.md` files are prompt text injected into tool descriptions, not documentation. | [schmidtdse.github.io/geo-query](https://schmidtdse.github.io/geo-query/); README |
| [SchmidtDSE/geo-query-wasm](https://github.com/SchmidtDSE/geo-query-wasm) | geo-query's tools in a browser Web Worker on DuckDB-wasm. Same tool names and guidance, fetched from geo-query at a pinned commit. | [docs](https://schmidtdse.github.io/geo-query-wasm/docs/) |
| [SchmidtDSE/geo-workflows](https://github.com/SchmidtDSE/geo-workflows) | Produces the datasets and their STAC metadata. Configuration and k8s Job YAML only; no processing code. Dataset requests are filed here. | [schmidtdse.github.io/geo-workflows](https://schmidtdse.github.io/geo-workflows/); [STAC Browser](https://radiantearth.github.io/stac-browser/#/external/s3-west.nrp-nautilus.io/public-data/stac/catalog.json) |
| [boettiger-lab/datasets](https://github.com/boettiger-lab/datasets) | The `cng-datasets` CLI and Python package that geo-workflows runs. | README |
| [boettiger-lab/open-llm-proxy](https://github.com/boettiger-lab/open-llm-proxy) | OpenAI-compatible proxy in front of NRP, OpenRouter and other model hosts. Holds provider keys, decides which models each app key may use (tiers), logs every request. | README, `LOGGING.md`, `CHANGELOG.md` |
| boettiger-lab/glen-ops (private) | Registry of deployed apps and their pins, rollout records, fleet and backup monitoring. | `AGENTS.md`, `APPS.md`, `BY_DESIGN.md` |
| boettiger-lab/glen-benchmark (private) | Question banks, gold answers and model benchmark runs. | README |

Old names still appear in issues and code comments, and GitHub redirects them:
`boettiger-lab/geo-agent` is glen, `geo-agent-template` is glen-template, `mcp-data-server`
is geo-query, `data-workflows` is geo-workflows, `geo-agent-ops` is glen-ops.

## Which repo owns the problem

Find the layer where the wrong thing first appears. A single investigation often yields two
issues, one for a data defect and one for the client's failure to cope with it. File both
and link them.

| Symptom | Repo |
|---|---|
| Wrong `collection_id` or asset key, bad filter syntax, wrong layer style in one app, the app's prompt or its model default | the app repo |
| Map, layer panel, legend, chat UI, report, a map tool, a renderer that cannot show a valid asset, an upload or draw tool | glen |
| The agent loop itself: tool-call parsing, retries, the model picker list, MCP connection handling, chat export | glen-harness |
| An explorer page's panels, charts, precompute or report export | glen-charts |
| The scaffold, its `k8s/` or the shared nginx snippets | glen-template |
| The `query` tool errors, times out or runs out of memory; wrong SQL guidance in the tool description; hex tile registration fails; a general H3 or SQL pattern the model keeps getting wrong | geo-query |
| The same, only in the browser build | geo-query-wasm, unless geo-query fails the same way |
| The data are wrong: truncated hex parquet, bad COG, missing column, wrong CRS, a broken STAC link, a wrong or missing licence, a fact about one dataset the model needs (duplicate rows, sentinel codes, the id column) | geo-workflows |
| A request for a new dataset | geo-workflows, with `--template dataset-import.yml` |
| `cng-datasets` produces wrong output from correct input | boettiger-lab/datasets, with a tested minimal example |
| A model is refused (403), unroutable or missing from a tier; a proxy 5xx; log content | open-llm-proxy |
| Which app runs which release, a rollout, an app outage, backup and mirror state | glen-ops |

Two rules geo-query applies that shape where model mistakes go. A wrong answer caused by a
property of one dataset is fixed in that dataset's STAC (geo-workflows), not in a global
prompt. A general SQL or H3 pattern goes in geo-query's guidance files.

## Debugging from the logs

To know what happened in a chat, read two logs: the LLM proxy's log, for what the model
saw and decided, and geo-query's log, for the SQL that ran. The full procedure is in
open-llm-proxy: [`LOGGING.md`](https://github.com/boettiger-lab/open-llm-proxy/blob/main/LOGGING.md)
for access and schema, and its `.claude/skills/geo-agent-training` skill for the workflow
from a log to the layer that needs fixing. geo-query's README documents only the log line
format. Everything below needs `kubectl` on NRP.

**LLM proxy log.** From an open-llm-proxy checkout, run `./sync-logs.sh`. It copies the
log bucket to `/tmp/open-llm-proxy-logs/` with the read-only `rustfs-logs-read` key, and
DuckDB queries then read the local files. Add `LOGS_SECRET_NAMESPACE=schmidtdse` for apps
in `schmidtdse`, which have their own proxy and bucket. Use these tiers:

- `sessions/**/*.parquet`: one row per turn, request already joined to response. Start here
  for a finished conversation: filter on `origin` (the app's URL), order by `session_key`,
  `turn_idx`.
- `session-rollup/**/*.parquet`: one row per session, with turns, tokens, cost and status.
  Use it for comparisons across apps or models, and filter `WHERE NOT session_key_synthetic`.
- `consolidated/**/*.parquet`: every request and response.
- `YYYY-MM-DD/*.jsonl`: today, before consolidation. For the last minute,
  `kubectl -n biodiversity logs deployment/open-llm-proxy --since=10m | grep '"origin":"https://<app>…"'`.

Read `user_message_this_turn`, not `user_question`, which repeats the session's first
message on every turn. The `client` field carries the glen version, so a change in
behaviour can be matched to a release.

**Never read the logs with the general NRP key** (`aws` Secret, `LOG_S3_KEY`): it can delete
every bucket. The scoped read key is all that reading needs.

**geo-query log.** Pod stdout only, so it lasts as long as the pod. Each query logs
`🔍 Executing [<namespace>/<app>]: <sql>` and then
`⏱️ Query done [<namespace>/<app>] ok|error|time-limit in Ns (waited Ns for a slot)`.
The app label comes from the `X-Glen-App` header the app's nginx adds.

```bash
for pod in $(kubectl -n biodiversity get pods -l app=duckdb-mcp -o name); do
  kubectl -n biodiversity logs "$pod" --since=24h | grep -E '🔍 Executing|⏱️ Query done|SQL Error'
done
```

The shared server is `duckdb-mcp` in both `biodiversity` and `schmidtdse`. Apps with
private data run their own copy (`wyoming-mcp`, `cacao-mcp`, `wallacea-mcp`, …), and its
log is the one to read for them. `dev-duckdb-mcp` runs geo-query's `main`.

**App nginx log.** A 5xx or 499 on `/api/llm/` or `/api/mcp` is the user's view of a failed
request: `kubectl -n <ns> logs deployment/<app> -c nginx`. A slow turn can reach the user as
a 504 while the proxy logs a 200, because the proxy does not stream.

Read the logs in this order. The proxy turn shows which tool was called with which
arguments. geo-query's line at the same time shows whether the SQL failed, ran out of time
or waited for a slot. Then use the routing table above: a wrong path or column is a STAC
fix in geo-workflows, a structurally wrong query is geo-query guidance, and a loop or
dropped tool call is glen or glen-harness.

## Before you file

1. **Use the current release and docs.** Check what is current rather than trusting a number
   written anywhere, including here:
   `gh release view --repo SchmidtDSE/glen` (or glen-harness, glen-charts, geo-query,
   geo-query-wasm, boettiger-lab/datasets). An app may pin an older tag; reproduce on the
   current release before blaming the library.
2. **Read the repo's `AGENTS.md` and the issue template.** geo-workflows has issue forms and
   points `cng-datasets` bugs at boettiger-lab/datasets. Use the `external-issue-templates`
   skill.
3. **Check it is not deliberate.** glen keeps settled decisions in `docs/design/`;
   open-llm-proxy refuses streaming on purpose; glen-template's pin floats ahead of the fleet
   on purpose. Search open and closed issues first.
4. **Bring evidence.** The app URL and its pinned tag, the query or request you ran, the
   response or error, and the STAC or object URL. For a data defect, a query someone can
   re-run. For a `cng-datasets` bug, a minimal reproducible example.
5. **Keep it short.** State the defect and how to verify the fix. Leave out backstory and
   anything sensitive (keys, internal hostnames, incident detail): several of these repos
   are public.
6. **Link both directions.** Mention the app issue or PR that surfaced the problem, and
   comment there with the upstream issue.

## Editing versus filing

Each repo's owner controls its code. Working from an app repo or glen-ops, you may edit the
app and its own configuration, but not glen, glen-harness, glen-charts, geo-query,
geo-query-wasm, geo-workflows, datasets or open-llm-proxy unless you are working in that
repo for its owner. Filing an issue in the owning repo is always in scope. When an app change
needs a backend change (a model allowed in a tier, a new MCP tool), file it there and wait.
