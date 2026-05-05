# Thin wrapper around the GitHub Public Events API.
#
# Authentication (optional):
#   - Set ENV["GITHUB_TOKEN"] to a Personal Access Token (classic or fine-grained).
#   - Authenticated requests use your account quota (~5,000 req/hour for PAT).
#
# Rate-limit strategy (unauthenticated if no token):
#   - GitHub allows 60 requests/hour per IP.
#   - We use ETag / conditional GET so unchanged responses cost nothing
#     (see GitHub docs for how 304 interacts with rate limits).
#   - When the X-RateLimit-Remaining header reaches 0 we raise RateLimitedError
#     with the reset timestamp so callers can back off rather than burning retries.
#   - We also honour the X-Poll-Interval header GitHub returns for /events.
#
require "addressable/uri"

class GithubClient
  BASE_URL = "https://api.github.com"

  class RateLimitedError < StandardError
    attr_reader :reset_at

    def initialize(reset_at)
      @reset_at = reset_at
      super("GitHub rate limit reached. Resets at #{reset_at}")
    end
  end

  class NotModifiedError < StandardError; end

  class ApiError < StandardError
    attr_reader :status

    def initialize(status, body)
      @status = status
      super("GitHub API error #{status}: #{body}")
    end
  end

  # Returns [Array<Hash>, response_metadata]
  # response_metadata: { etag:, poll_interval: }
  #
  def fetch_public_events(etag: nil)
    response = connection.get("/events") do |req|
      req.headers["If-None-Match"] = etag if etag.present?
    end

    handle_rate_limit!(response)

    if response.status == 304
      Rails.logger.info "[GithubClient] 304 Not Modified — no new events"
      raise NotModifiedError
    end

    unless response.success?
      raise ApiError.new(response.status, response.body)
    end

    meta = {
      etag:          response.headers["ETag"],
      poll_interval: response.headers["X-Poll-Interval"]&.to_i || 60,
    }

    [JSON.parse(response.body), meta]
  end

  # Generic GET by URL — used for actor/repo enrichment.
  # Returns parsed Hash or raises.
  #
  # Uses Addressable because Ruby's URI rejects valid GitHub URLs whose path
  # contains bot logins like `github-actions[bot]` (square brackets).
  def fetch_url(url)
    path = Addressable::URI.parse(url).request_uri
    response = connection.get(path)

    handle_rate_limit!(response)

    unless response.success?
      raise ApiError.new(response.status, response.body)
    end

    JSON.parse(response.body)
  end

  private

  def connection
    @connection ||= Faraday.new(url: BASE_URL) do |f|
      f.headers["Accept"]     = "application/vnd.github.v3+json"
      f.headers["User-Agent"] = "github-ingestor/1.0"
      token = ENV.fetch("GITHUB_TOKEN", "").strip
      f.headers["Authorization"] = "Bearer #{token}" if token.present?
      f.request  :retry, max: 3, interval: 2, backoff_factor: 2,
                          exceptions: [Faraday::TimeoutError, Faraday::ConnectionFailed]
      f.adapter  Faraday.default_adapter
    end
  end

  def handle_rate_limit!(response)
    remaining = response.headers["X-RateLimit-Remaining"]&.to_i
    reset_epoch = response.headers["X-RateLimit-Reset"]&.to_i

    return unless remaining == 0

    reset_at = reset_epoch ? Time.at(reset_epoch) : Time.now + 60
    raise RateLimitedError.new(reset_at)
  end
end
