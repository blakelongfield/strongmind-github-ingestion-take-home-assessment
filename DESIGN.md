# Design Brief — GitHub Push Event Ingestor

## How I Understood the Problem

The goal is a background service that continuously harvests GitHub public push events,
structures them for future querying, and enriches them with contextual actor/repo data —
with **unauthenticated** GitHub access as the graded path (60 req/hr), meaning rate limits
are tight and must be treated as a first-class concern rather than an afterthought.

Optional `GITHUB_TOKEN` is supported for local development only; submission instructions
ask for the public API without auth.

Three tensions defined the design:
1. **Throughput vs. quota** — unauthenticated GitHub gives 60 req/hr total.
2. **Freshness vs. waste** — polling frequently risks hitting limits; polling lazily
   misses events that age off GitHub's sliding window (~90 events exposed at once).
3. **Simplicity vs. durability** — the service must survive restarts without
   re-inserting or losing data.

---

## Proposed Architecture

```
┌──────────────────────────────────────────────────────┐
│  rake github:ingest  (docker compose run --rm ingest) │
│                                                        │
│  IngestionOrchestrator (poll loop)                     │
│   │                                                    │
│   ├── GithubClient          ← HTTP / rate-limit layer  │
│   ├── EventIngestionService ← filter + persist         │
│   └── EnrichmentService     ← actor + repo fetch       │
│        └── GithubClient                               │
│                                                        │
│  Rails API (docker compose up)                         │
│   └── GET /api/v1/push_events  ← inspection endpoint  │
└──────────────────────────────────────────────────────┘
         │                        │
    PostgreSQL               ingestion_cursors
    push_events              (ETag + poll state)
    actor_enrichments
    repo_enrichments
```

**Single-process, synchronous pipeline.** No background job framework (Sidekiq, etc.)
is needed given the low throughput. The Rake task is the long-running process;
Docker Compose restarts it on crash.

---

## Data Model

| Table               | Purpose                                                    |
|---------------------|------------------------------------------------------------|
| `push_events`       | One row per GitHub PushEvent. Structured + raw JSON stored.|
| `actor_enrichments` | One row per GitHub login; fetched once, never re-fetched.  |
| `repo_enrichments`  | One row per repo ID; same dedup strategy.                  |
| `ingestion_cursors` | Stores ETag / poll interval; `last_event_id` records the max event id from the last full JSON response (visibility only). |

All tables use PostgreSQL-native `jsonb` for raw payloads, enabling future
GIN-indexed JSON querying without schema changes.

---

## Rate Limit Strategy

**Problem:** 60 unauthenticated req/hr ≈ 1 req/min. Each enrichment cycle
potentially fans out to 2 additional calls (actor + repo). With 30 push events
per cycle, this could amplify to 60+ calls — consuming the entire hour quota
in one cycle.

**Solutions applied:**

1. **ETag / Conditional GET on `/events`**
   The main poll uses `If-None-Match`. A 304 means "nothing new" so we skip
   re-parsing the body. Check GitHub’s current REST documentation for how
   conditional requests interact with rate limiting; we treat ETag polling as the
   primary way to avoid redundant work. We persist the ETag in `ingestion_cursors`
   so it survives restarts.

2. **Respect `X-Poll-Interval`**
   GitHub returns a `X-Poll-Interval` header (typically 60s). We never sleep
   less than this value. Violating it would result in temporary IP bans.

3. **Enrichment deduplication**
   Before making any actor/repo API call, we check if the record already exists
   in the DB. A repo or actor seen across 100 push events only ever triggers
   **one** enrichment fetch. Over time the local cache warms up and enrichment
   API calls approach zero.

4. **Graceful backoff on RateLimitedError**
   When `X-RateLimit-Remaining` hits 0 we compute `reset_at - now` and sleep
   that duration inside the cycle handler, then resume. No crash, no spin-loop.
   The outer loop also sleeps for `X-Poll-Interval` afterward, so after a limit
   hit you may see **two** sleeps in sequence by design (extra conservative).

---

## Idempotency & Restart Safety (Extension B)

- `push_events.github_id` has a `UNIQUE` index. Duplicate events from repeated
  polls are skipped (validation / `RecordNotUnique`) — that is the restart story
  for ingestion.
- `ingestion_cursors.etag` persists the ETag across restarts, so the first
  post-restart poll is a conditional GET.
- `ingestion_cursors.last_event_id` stores the maximum event `id` from the last
  poll that returned a JSON body — useful for debugging; **idempotency does not
  depend on skipping by id** (GitHub can reorder within the feed window).
- Enrichment is idempotent: `ActorEnrichment` and `RepoEnrichment` both have
  unique indexes. Events with `enrichment_status` **pending** or **failed** are
  eligible for the next enrichment pass (ingestion loop or `rake github:enrich`).

---

## Testing Strategy (Extension D)

**What was tested and why:**

- **Model validations** — ensures DB constraints match application expectations;
  catches schema drift early.
- **EventIngestionService** — core business logic; tested for correct field
  mapping, PushEvent filtering, idempotency, and malformed-input resilience.
- **GithubClient** — all HTTP edge cases stubbed with WebMock: 304, rate limit,
  500 error. This isolates the integration boundary cheaply.
- **EnrichmentService** — validates dedup logic (actor/repo fetched only once
  across multiple events), failure marking, and no-op on empty queue.
- **Request specs** — thin smoke test of the inspection API to catch routing
  or serialization regressions.

**What was intentionally not tested:**

- `IngestionOrchestrator` — the coordination logic; would require time-mocking
  and sleep injection. The component is simple enough that the service-level
  tests provide sufficient coverage.
- Database migrations themselves — Rails convention is to trust them.

---

## Key Tradeoffs & Assumptions

| Decision | Tradeoff |
|----------|----------|
| Synchronous pipeline | Simple, observable, no infra overhead — but cannot parallelise enrichment |
| No Sidekiq / job queue | Removes ops burden; enrichment slightly delayed (runs after each ingest cycle) |
| `jsonb` raw payload | Future-proof for JSON querying; slight write overhead vs plain `text` |
| No auth token | Limits to 60 req/hr; authenticated token would give 5000/hr but was excluded by spec |
| Enrichment as best-effort | Hard failures set `failed` and are picked up on the next enrichment pass (or `rake github:enrich`); rate limits leave `pending` |

---

## What Was Intentionally Not Built

- **Object storage (Extension C)** — avatar storage adds S3/MinIO infra without
  clear analytical value given the brief; avatar URLs are stored and can be
  fetched on demand.
- **Admin UI / dashboards** — a query-able API endpoint covers the stated need.
- **Webhook receiver** — polling is simpler to run locally and aligns with the spec.
- **Event replay / backfill** — GitHub's public event window is ~90 events;
  there is no API for historical backfill without auth.
