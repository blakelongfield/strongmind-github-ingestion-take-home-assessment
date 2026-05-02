# Responsible for:
#   1. Filtering raw GitHub event payloads to PushEvent type only.
#   2. Persisting each PushEvent idempotently (INSERT ... ON CONFLICT DO NOTHING).
#   3. Returning stats for the caller / logging.
#
# Idempotency (Extension B):
#   We use github_id as the unique natural key. Duplicate events from repeated
#   polls are silently skipped via the unique index + upsert strategy.
#   This makes ingestion fully restartable — re-running after a crash yields
#   the same DB state as if it had never crashed.
#
class EventIngestionService
  Result = Struct.new(:inserted, :skipped, :errors, keyword_init: true)

  def call(raw_events)
    inserted = 0
    skipped  = 0
    errors   = 0

    raw_events.each do |raw|
      next unless raw["type"] == "PushEvent"

      begin
        process_event(raw)
        inserted += 1
      rescue ActiveRecord::RecordNotUnique
        # Duplicate from DB unique index (concurrent insert / upsert path).
        skipped += 1
        Rails.logger.debug "[EventIngestionService] Skipped duplicate event #{raw['id']}"
      rescue ActiveRecord::RecordInvalid => e
        # create! validates first — duplicate github_id raises validation error, not RecordNotUnique.
        if duplicate_github_id_error?(e)
          skipped += 1
          Rails.logger.debug "[EventIngestionService] Skipped duplicate event #{raw['id']}"
        else
          errors += 1
          Rails.logger.error "[EventIngestionService] Failed to process event #{raw['id']}: #{e.message}"
        end
      rescue => e
        errors += 1
        Rails.logger.error "[EventIngestionService] Failed to process event #{raw['id']}: #{e.message}"
      end
    end

    Rails.logger.info "[EventIngestionService] Cycle complete: inserted=#{inserted} skipped=#{skipped} errors=#{errors}"
    Result.new(inserted: inserted, skipped: skipped, errors: errors)
  end

  private

  def process_event(raw)
    payload = raw.fetch("payload", {})
    repo    = raw.fetch("repo", {})
    actor   = raw.fetch("actor", {})

    PushEvent.create!(
      github_id:    raw.fetch("id"),
      repo_id:      repo.fetch("id", "").to_s,
      repo_name:    repo.fetch("name", ""),
      push_id:      payload.fetch("push_id", "").to_s,
      ref:          payload.fetch("ref", ""),
      head:         payload.fetch("head", ""),
      before:       payload.fetch("before", ""),
      actor_login:  actor.fetch("login", ""),
      raw_payload:  raw,
    )

    Rails.logger.info "[EventIngestionService] Persisted PushEvent github_id=#{raw['id']} repo=#{repo['name']}"
  end

  def duplicate_github_id_error?(error)
    return false unless error.record.is_a?(PushEvent)

    # Rails 8 records uniqueness as details[:github_id] => [{ error: :taken, ... }];
    # errors.added?(:github_id, :taken) can be false depending on API/options.
    Array.wrap(error.record.errors.details[:github_id]).any? { |h| h[:error] == :taken }
  end
end
