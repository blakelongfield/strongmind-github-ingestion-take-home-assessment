# GitHub Push Event Ingestor

A Rails API service that ingests GitHub public push events, enriches them with
actor and repository data, and stores them in PostgreSQL for future analysis.

---

## Prerequisites

- Docker Desktop (macOS)
- Docker Compose v2

---

## Quick Start

### 1. Start the system

```bash
docker compose up --build
```

This will:
- Build the Rails image
- Start PostgreSQL
- Run `db:create` and `db:migrate` automatically via the entrypoint
- Start the Rails API server at **http://localhost:3001** (host port mapped from container `3000`; see `docker-compose.yml`)

### 2. Run Ingestion

In a **separate terminal**:

```bash
docker compose run --rm ingest
```

This runs the ingestion loop continuously. It will:
- Poll `https://api.github.com/events` every 60 seconds (or as directed by `X-Poll-Interval`)
- Filter and persist PushEvents
- Enrich each event with actor + repo data from GitHub

**To run a fixed number of cycles** (useful for one-shot testing):

```bash
INGEST_CYCLES=3 docker compose run --rm -e INGEST_CYCLES=3 ingest
```

### 3. Run Tests

```bash
docker compose run --rm test
```

---

## How to Verify It's Working

### Logs to expect

**During ingestion:** run `docker compose run --rm ingest` in a terminal and watch **that process’s stdout** (recommended). If you run ingest as a long-lived Compose service instead, use `docker compose logs -f <service>`. Example lines:

```
[Orchestrator] Starting ingestion loop (max_cycles=infinite)
[Orchestrator] === Cycle 1 ===
[GithubClient] (HTTP GET /events)
[Orchestrator] Fetched 30 raw events (etag="abc123")
[EventIngestionService] Persisted PushEvent github_id=31234567890 repo=octocat/hello-world
[EventIngestionService] Cycle complete: inserted=5 skipped=0 errors=0
[EnrichmentService] Enriching 5 event(s)
[EnrichmentService] Persisted ActorEnrichment login=octocat
[EnrichmentService] Persisted RepoEnrichment repo_id=12345
[Orchestrator] Sleeping 60s until next poll
```

**On subsequent cycles (ETag hit, no new events):**

```
[GithubClient] 304 Not Modified — no new events
[Orchestrator] No new events (304). Sleeping.
[Orchestrator] Sleeping 60s until next poll
```

**On rate limit:**

```
[Orchestrator] Rate limited. Sleeping 58s until 2024-01-01 01:00:00 UTC
```

### Database tables to check

Connect to the DB:

```bash
docker compose exec db psql -U github_ingestor -d github_ingestor_development
```

```sql
-- Count ingested push events
SELECT COUNT(*) FROM push_events;

-- View latest events with structured fields
SELECT github_id, repo_name, ref, head, actor_login, enrichment_status, created_at
FROM push_events
ORDER BY created_at DESC
LIMIT 10;

-- Check enriched actors
SELECT login, name, location, followers FROM actor_enrichments LIMIT 10;

-- Check enriched repos
SELECT full_name, language, stargazers_count FROM repo_enrichments LIMIT 10;

-- Check poll cursor state
SELECT * FROM ingestion_cursors;

-- Count by enrichment status
SELECT enrichment_status, COUNT(*) FROM push_events GROUP BY enrichment_status;
```

### API inspection

```bash
# List latest push events (structured fields, no raw JSON)
curl http://localhost:3001/api/v1/push_events | jq .

# Inspect a specific event including raw payload
curl http://localhost:3001/api/v1/push_events/1 | jq .
```

### How long before results appear

- **First events:** within ~10–30 seconds of running `ingest` (time to fetch + persist)
- **Enrichment:** within the same cycle after ingestion, and on later cycles even when
  the events poll returns 304 (so backlog / retries still drain)
- **Subsequent cycles:** GitHub's `X-Poll-Interval` is 60 seconds, so new events
  appear at most every 60 seconds

---

## Architecture Overview

```
rake github:ingest (long-running poll loop)
  └─ IngestionOrchestrator
       ├─ GithubClient          — HTTP + rate-limit handling
       ├─ EventIngestionService — filter PushEvents, idempotent persist
       └─ EnrichmentService     — fetch actor/repo, dedup by login/repo_id
```

See [DESIGN.md](DESIGN.md) for the full design brief, tradeoffs, and architecture.

---

## Configuration

| Environment Variable | Default | Description |
|----------------------|---------|-------------|
| `DATABASE_URL`       | set in compose | PostgreSQL connection string |
| `RAILS_ENV`          | `development` | Rails environment |
| `INGEST_CYCLES`      | unset (infinite) | Number of poll cycles before stopping |
| `RAILS_LOG_TO_STDOUT`| `true` | Ensures logs visible via `docker compose logs` |
| `GITHUB_TOKEN`       | unset | **Optional.** Leave unset for the assessment (unauthenticated API). A PAT increases quota for local dev only; see `.env.example`. |

### Retrying enrichment

Events move to `failed` when enrichment errors (other than rate-limit backoff). The main loop retries **pending** and **failed** rows. You can also run a one-off pass:

```bash
docker compose run --rm app bundle exec rake github:enrich
```

---

## Project Structure

```
app/
  models/
    push_event.rb           # Core event model (structured + raw fields)
    actor_enrichment.rb     # Enriched actor/user data
    repo_enrichment.rb      # Enriched repository data
    ingestion_cursor.rb     # Tracks ETag + poll state for restart safety
  services/
    github_client.rb        # HTTP wrapper, rate-limit + ETag handling
    event_ingestion_service.rb  # Filters + persists PushEvents
    enrichment_service.rb   # Fetches + caches actor/repo data
    ingestion_orchestrator.rb   # Poll loop coordinator
  controllers/
    api/v1/push_events_controller.rb  # Inspection API
db/
  migrate/                  # 4 migrations: events, actors, repos, cursors
lib/
  tasks/github.rake         # rake github:ingest + rake github:enrich
spec/
  models/                   # Validation + scope tests
  services/                 # Business logic unit tests
  requests/                 # API endpoint smoke tests
  support/github_api_stubs.rb  # Shared WebMock helpers
```
