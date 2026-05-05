# Coordinates the full ingestion cycle:
#   1. Fetch events from GitHub (respecting ETag / 304 optimisation)
#   2. Persist new PushEvents via EventIngestionService
#   3. Enrich pending events via EnrichmentService
#   4. Persist cursor state for restart safety (Extension B)
#   5. Sleep for the poll interval indicated by GitHub (rate-limit awareness)
#
# Rate limit handling:
#   - Uses ETag-based conditional GET. A 304 response is free (no quota cost)
#     and means "nothing new" — we skip ingest and sleep.
#   - On RateLimitedError we compute sleep duration until reset and wait.
#   - The X-Poll-Interval header from GitHub is respected as a minimum sleep.
#     We never poll faster than GitHub asks.
#
class IngestionOrchestrator
  DEFAULT_POLL_INTERVAL = 60 # seconds
  MIN_POLL_INTERVAL     = 10 # never poll faster than this

  def initialize(
    client:      GithubClient.new,
    ingestion:   EventIngestionService.new,
    enrichment:  EnrichmentService.new,
    max_cycles:  nil
  )
    @client     = client
    @ingestion  = ingestion
    @enrichment = enrichment
    @max_cycles = max_cycles  # nil = run forever
  end

  def run
    Rails.logger.info "[Orchestrator] Starting ingestion loop (max_cycles=#{@max_cycles || 'infinite'})"
    cursor = IngestionCursor.for_source
    cycles = 0

    loop do
      cycles += 1
      Rails.logger.info "[Orchestrator] === Cycle #{cycles} ==="

      poll_interval = run_cycle(cursor)

      if @max_cycles && cycles >= @max_cycles
        Rails.logger.info "[Orchestrator] Reached max_cycles=#{@max_cycles}. Stopping."
        break
      end

      sleep_duration = [poll_interval, MIN_POLL_INTERVAL].max
      Rails.logger.info "[Orchestrator] Sleeping #{sleep_duration}s until next poll"
      sleep(sleep_duration)
    end
  end

  private

  # Returns the number of seconds to sleep before next poll.
  def run_cycle(cursor)
    raw_events, meta = @client.fetch_public_events(etag: cursor.etag)

    # Persist cursor state immediately so a crash mid-cycle doesn't lose the ETag.
    cursor.update!(
      etag:                 meta[:etag],
      poll_interval_seconds: meta[:poll_interval] || DEFAULT_POLL_INTERVAL,
    )

    Rails.logger.info "[Orchestrator] Fetched #{raw_events.size} raw events (etag=#{meta[:etag]})"

    @ingestion.call(raw_events)

    # Highest GitHub event id in this response (operational visibility / debugging).
    if raw_events.any?
      latest_id = raw_events.map { |e| e["id"] }.max
      cursor.update!(last_event_id: latest_id)
    end

    @enrichment.enrich_pending

    meta[:poll_interval] || DEFAULT_POLL_INTERVAL

  rescue GithubClient::NotModifiedError
    Rails.logger.info "[Orchestrator] No new events (304). Sleeping."
    # Still process backlog (e.g. pending/failed from rate limits or earlier cycles).
    @enrichment.enrich_pending
    cursor.poll_interval_seconds || DEFAULT_POLL_INTERVAL

  rescue GithubClient::RateLimitedError => e
    sleep_secs = [(e.reset_at - Time.now).ceil, 60].max
    Rails.logger.warn "[Orchestrator] Rate limited. Sleeping #{sleep_secs}s until #{e.reset_at}"
    sleep(sleep_secs)
    DEFAULT_POLL_INTERVAL

  rescue => e
    Rails.logger.error "[Orchestrator] Unexpected error in cycle: #{e.class} — #{e.message}"
    Rails.logger.error e.backtrace&.first(5)&.join("\n")
    @enrichment.enrich_pending
    DEFAULT_POLL_INTERVAL # back off and retry next cycle
  end
end
