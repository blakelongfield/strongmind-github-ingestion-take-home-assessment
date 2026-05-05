require "rails_helper"

RSpec.describe GithubClient do
  subject(:client) { described_class.new }

  describe "#fetch_public_events" do
    context "with a successful response" do
      before { stub_events_api(events: [GithubApiStubs::SAMPLE_PUSH_EVENT], etag: "\"etag123\"") }

      it "returns events and metadata" do
        events, meta = client.fetch_public_events
        expect(events).to be_an(Array)
        expect(events.first["type"]).to eq("PushEvent")
        expect(meta[:etag]).to eq("\"etag123\"")
        expect(meta[:poll_interval]).to eq(60)
      end
    end

    context "when GitHub returns 304 Not Modified" do
      before do
        stub_events_api(etag: "\"etag123\"")
        # subsequent conditional request returns 304
        stub_request(:get, "https://api.github.com/events")
          .with(headers: { "If-None-Match" => "\"etag123\"" })
          .to_return(status: 304)
      end

      it "raises NotModifiedError" do
        expect {
          client.fetch_public_events(etag: "\"etag123\"")
        }.to raise_error(GithubClient::NotModifiedError)
      end
    end

    context "when rate limited" do
      before { stub_rate_limited }

      it "raises RateLimitedError" do
        expect {
          client.fetch_public_events
        }.to raise_error(GithubClient::RateLimitedError)
      end
    end

    context "when API returns an error" do
      before do
        stub_request(:get, "https://api.github.com/events")
          .to_return(status: 500, body: "Internal Server Error")
      end

      it "raises ApiError" do
        expect { client.fetch_public_events }.to raise_error(GithubClient::ApiError)
      end
    end
  end

  describe "#fetch_url" do
    before { stub_actor_api }

    it "returns parsed JSON" do
      result = client.fetch_url("https://api.github.com/users/octocat")
      expect(result["login"]).to eq("octocat")
    end

    it "accepts GitHub bot URLs with square brackets in the path" do
      stub_request(:get, %r{\Ahttps://api\.github\.com/users/github-actions})
        .to_return(
          status: 200,
          headers: { "Content-Type" => "application/json" },
          body: { "login" => "github-actions[bot]", "id" => 99 }.to_json,
        )

      url = "https://api.github.com/users/github-actions[bot]"
      expect(client.fetch_url(url)["login"]).to eq("github-actions[bot]")
    end
  end
end
