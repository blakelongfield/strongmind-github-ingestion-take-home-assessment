module GithubApiStubs
  SAMPLE_PUSH_EVENT = {
    "id"   => "31234567890",
    "type" => "PushEvent",
    "actor" => {
      "id"    => 1,
      "login" => "octocat",
      "url"   => "https://api.github.com/users/octocat",
    },
    "repo" => {
      "id"   => 12345,
      "name" => "octocat/hello-world",
      "url"  => "https://api.github.com/repos/octocat/hello-world",
    },
    "payload" => {
      "push_id" => 99991111,
      "ref"     => "refs/heads/main",
      "head"    => "aaabbbccc",
      "before"  => "000000000",
      "commits" => [],
    },
    "created_at" => "2024-01-01T00:00:00Z",
  }.freeze

  SAMPLE_WATCH_EVENT = {
    "id"   => "31234567891",
    "type" => "WatchEvent",
    "actor" => { "login" => "someuser", "url" => "https://api.github.com/users/someuser" },
    "repo"  => { "id" => 99, "name" => "someuser/somerepo", "url" => "https://api.github.com/repos/someuser/somerepo" },
    "payload" => { "action" => "started" },
  }.freeze

  SAMPLE_ACTOR_RESPONSE = {
    "login"        => "octocat",
    "id"           => 1,
    "name"         => "The Octocat",
    "company"      => "GitHub",
    "location"     => "San Francisco",
    "avatar_url"   => "https://github.com/images/octocat.png",
    "public_repos" => 8,
    "followers"    => 4000,
  }.freeze

  SAMPLE_REPO_RESPONSE = {
    "id"               => 12345,
    "full_name"        => "octocat/hello-world",
    "description"      => "Hello World!",
    "language"         => "Ruby",
    "stargazers_count" => 42,
    "forks_count"      => 7,
    "private"          => false,
    "default_branch"   => "main",
    "owner"            => { "login" => "octocat" },
  }.freeze

  def stub_events_api(events: [SAMPLE_PUSH_EVENT], etag: "abc123", poll_interval: 60, status: 200)
    stub_request(:get, "https://api.github.com/events")
      .to_return(
        status: status,
        headers: {
          "Content-Type"       => "application/json",
          "ETag"               => etag,
          "X-RateLimit-Remaining" => "59",
          "X-Poll-Interval"    => poll_interval.to_s,
        },
        body: events.to_json,
      )
  end

  def stub_events_api_304(etag: "abc123")
    stub_request(:get, "https://api.github.com/events")
      .with(headers: { "If-None-Match" => etag })
      .to_return(status: 304, headers: { "ETag" => etag })
  end

  def stub_rate_limited
    stub_request(:get, "https://api.github.com/events")
      .to_return(
        status: 200,
        headers: { "X-RateLimit-Remaining" => "0", "X-RateLimit-Reset" => (Time.now + 60).to_i.to_s },
        body: [].to_json,
      )
  end

  def stub_actor_api(login: "octocat", response: SAMPLE_ACTOR_RESPONSE)
    stub_request(:get, "https://api.github.com/users/#{login}")
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: response.to_json)
  end

  def stub_repo_api(name: "octocat/hello-world", response: SAMPLE_REPO_RESPONSE)
    stub_request(:get, "https://api.github.com/repos/#{name}")
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: response.to_json)
  end
end

RSpec.configure do |config|
  config.include GithubApiStubs
end
