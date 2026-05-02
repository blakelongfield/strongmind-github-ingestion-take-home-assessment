require "rails_helper"

RSpec.describe EventIngestionService do
  subject(:service) { described_class.new }

  describe "#call" do
    context "with a valid PushEvent" do
      it "persists the event" do
        raw = [GithubApiStubs::SAMPLE_PUSH_EVENT]
        expect { service.call(raw) }.to change(PushEvent, :count).by(1)
      end

      it "stores structured queryable fields" do
        service.call([GithubApiStubs::SAMPLE_PUSH_EVENT])
        event = PushEvent.last

        expect(event.github_id).to   eq("31234567890")
        expect(event.repo_id).to     eq("12345")
        expect(event.repo_name).to   eq("octocat/hello-world")
        expect(event.push_id).to     eq("99991111")
        expect(event.ref).to         eq("refs/heads/main")
        expect(event.head).to        eq("aaabbbccc")
        expect(event.before).to      eq("000000000")
        expect(event.actor_login).to eq("octocat")
      end

      it "stores the raw payload for audit purposes" do
        service.call([GithubApiStubs::SAMPLE_PUSH_EVENT])
        expect(PushEvent.last.raw_payload).to be_a(Hash)
        expect(PushEvent.last.raw_payload["type"]).to eq("PushEvent")
      end

      it "sets enrichment_status to pending" do
        service.call([GithubApiStubs::SAMPLE_PUSH_EVENT])
        expect(PushEvent.last.enrichment_status).to eq("pending")
      end
    end

    context "with non-PushEvent types" do
      it "ignores WatchEvent" do
        raw = [GithubApiStubs::SAMPLE_WATCH_EVENT]
        expect { service.call(raw) }.not_to change(PushEvent, :count)
      end

      it "processes only PushEvents in a mixed batch" do
        raw = [GithubApiStubs::SAMPLE_PUSH_EVENT, GithubApiStubs::SAMPLE_WATCH_EVENT]
        expect { service.call(raw) }.to change(PushEvent, :count).by(1)
      end
    end

    context "idempotency (Extension B)" do
      it "does not insert duplicate events" do
        raw = [GithubApiStubs::SAMPLE_PUSH_EVENT]
        service.call(raw)

        expect { service.call(raw) }.not_to change(PushEvent, :count)
      end

      it "returns correct skip count for duplicates" do
        raw = [GithubApiStubs::SAMPLE_PUSH_EVENT]
        service.call(raw)
        result = service.call(raw)

        expect(result.skipped).to eq(1)
        expect(result.inserted).to eq(0)
      end
    end

    context "with malformed events" do
      it "does not crash and counts as an error" do
        raw = [{ "type" => "PushEvent", "id" => nil }]
        expect { service.call(raw) }.not_to raise_error
        result = service.call(raw)
        expect(result.errors).to be >= 1
      end
    end
  end
end
