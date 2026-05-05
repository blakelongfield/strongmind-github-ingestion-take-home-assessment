# Fetches actor (user) and repository data from GitHub for each PushEvent
# that has not yet been enriched.
#
# Deduplication strategy (avoids unnecessary repeated fetches):
#   - ActorEnrichment and RepoEnrichment each have a unique index on their
#     natural key (login, github_repo_id).
#   - Before making an API call we first check if the record already exists;
#     if it does we skip the network round-trip entirely.
#   - This means a repository or actor seen in 1000 push events only ever
#     results in ONE API call, regardless of how many events we ingest.
#
# Fan-out control (Extension A):
#   - We process events one at a time synchronously. This service is invoked
#     from a Rake task which can be run as a one-shot or in a loop.
#   - The ingestion loop naturally throttles enrichment to the rate at which
#     PushEvents arrive, preventing API amplification.
#
class EnrichmentService
  def initialize(client: GithubClient.new)
    @client = client
  end

  # Processes rows with enrichment_status `pending` or `failed` (retries).
  def enrich_pending(batch_size: 50)
    events = PushEvent.awaiting_enrichment.limit(batch_size)

    if events.empty?
      Rails.logger.info "[EnrichmentService] No pending events to enrich"
      return
    end

    Rails.logger.info "[EnrichmentService] Enriching #{events.count} event(s)"

    events.each do |event|
      enrich_event(event)
    end
  end

  private

  def enrich_event(event)
    actor_url = event.raw_payload.dig("actor", "url")
    repo_url  = event.raw_payload.dig("repo", "url")

    enrich_actor(event.actor_login, actor_url) if actor_url.present?
    enrich_repo(event.repo_id, repo_url)       if repo_url.present?

    event.mark_enriched!
    Rails.logger.info "[EnrichmentService] Enriched PushEvent github_id=#{event.github_id}"
  rescue GithubClient::RateLimitedError => e
    Rails.logger.warn "[EnrichmentService] Rate limited during enrichment — reset at #{e.reset_at}. Will retry next cycle."
    # Leave event as pending so next cycle retries
  rescue => e
    Rails.logger.error "[EnrichmentService] Enrichment failed for event #{event.github_id}: #{e.message}"
    event.mark_enrichment_failed!
  end

  def enrich_actor(login, url)
    if ActorEnrichment.exists?(login: login)
      Rails.logger.debug "[EnrichmentService] Actor '#{login}' already enriched — skipping fetch"
      return
    end

    data = @client.fetch_url(url)

    ActorEnrichment.create!(
      login:          data["login"],
      github_user_id: data["id"],
      name:           data["name"],
      company:        data["company"],
      location:       data["location"],
      avatar_url:     data["avatar_url"],
      public_repos:   data["public_repos"],
      followers:      data["followers"],
      raw_payload:    data,
    )

    Rails.logger.info "[EnrichmentService] Persisted ActorEnrichment login=#{login}"
  rescue ActiveRecord::RecordNotUnique
    Rails.logger.debug "[EnrichmentService] Actor '#{login}' race-condition duplicate — skipped"
  end

  def enrich_repo(repo_id, url)
    if RepoEnrichment.exists?(github_repo_id: repo_id)
      Rails.logger.debug "[EnrichmentService] Repo #{repo_id} already enriched — skipping fetch"
      return
    end

    data = @client.fetch_url(url)

    RepoEnrichment.create!(
      github_repo_id:  data["id"].to_s,
      full_name:       data["full_name"],
      description:     data["description"],
      language:        data["language"],
      stargazers_count: data["stargazers_count"],
      forks_count:     data["forks_count"],
      private:         data["private"] || false,
      default_branch:  data["default_branch"],
      owner_login:     data.dig("owner", "login"),
      raw_payload:     data,
    )

    Rails.logger.info "[EnrichmentService] Persisted RepoEnrichment repo_id=#{repo_id}"
  rescue ActiveRecord::RecordNotUnique
    Rails.logger.debug "[EnrichmentService] Repo #{repo_id} race-condition duplicate — skipped"
  end
end
