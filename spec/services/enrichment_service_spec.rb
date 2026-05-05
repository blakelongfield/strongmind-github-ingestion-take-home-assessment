require "rails_helper"

RSpec.describe EnrichmentService do
  subject(:service) { described_class.new }

  describe "#enrich_pending" do
    context "when there are pending events" do
      let!(:event) { create(:push_event, enrichment_status: "pending") }

      before do
        stub_actor_api
        stub_repo_api
      end

      it "fetches and persists actor data" do
        expect { service.enrich_pending }.to change(ActorEnrichment, :count).by(1)
        expect(ActorEnrichment.find_by(login: "octocat")).to be_present
      end

      it "fetches and persists repo data" do
        expect { service.enrich_pending }.to change(RepoEnrichment, :count).by(1)
      end

      it "marks the event as enriched" do
        service.enrich_pending
        expect(event.reload.enrichment_status).to eq("enriched")
      end
    end

    context "deduplication — avoids repeated fetches for same actor/repo" do
      let!(:event1) { create(:push_event, enrichment_status: "pending", github_id: "e1") }
      let!(:event2) { create(:push_event, enrichment_status: "pending", github_id: "e2") }

      before do
        stub_actor_api
        stub_repo_api
      end

      it "only fetches actor data once for the same login" do
        service.enrich_pending
        # Actor stub was only called once even though two events share the same actor
        expect(WebMock).to have_requested(:get, "https://api.github.com/users/octocat").once
      end

      it "only fetches repo data once for the same repo" do
        service.enrich_pending
        expect(WebMock).to have_requested(:get, "https://api.github.com/repos/octocat/hello-world").once
      end
    end

    context "when no pending events exist" do
      it "does nothing and does not raise" do
        expect { service.enrich_pending }.not_to raise_error
      end
    end

    context "when GitHub API fails during enrichment" do
      let!(:event) { create(:push_event, enrichment_status: "pending") }

      before do
        stub_request(:get, "https://api.github.com/users/octocat")
          .to_return(status: 500, body: "error")
        stub_actor_api
        stub_repo_api
      end

      it "marks the event as failed rather than crashing" do
        # Override the actor stub to fail
        stub_request(:get, "https://api.github.com/users/octocat")
          .to_return(status: 500, body: "error")

        service.enrich_pending
        expect(event.reload.enrichment_status).to eq("failed")
      end
    end

    context "when an event previously failed enrichment" do
      let!(:event) do
        create(:push_event, enrichment_status: "failed", github_id: "retry-event")
      end

      before do
        stub_actor_api
        stub_repo_api
      end

      it "retries and marks enriched when GitHub succeeds" do
        service.enrich_pending
        expect(event.reload.enrichment_status).to eq("enriched")
      end
    end
  end
end
