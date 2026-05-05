require "rails_helper"

RSpec.describe PushEvent, type: :model do
  describe "validations" do
    subject { build(:push_event) }

    it { is_expected.to validate_presence_of(:github_id) }
    it { is_expected.to validate_presence_of(:repo_id) }
    it { is_expected.to validate_presence_of(:repo_name) }
    it { is_expected.to validate_presence_of(:push_id) }
    it { is_expected.to validate_presence_of(:ref) }
    it { is_expected.to validate_presence_of(:head) }
    it { is_expected.to validate_presence_of(:before) }
    it { is_expected.to validate_presence_of(:actor_login) }
    it { is_expected.to validate_uniqueness_of(:github_id) }
    it { is_expected.to validate_inclusion_of(:enrichment_status).in_array(%w[pending enriched failed]) }
  end

  describe "#mark_enriched!" do
    it "transitions enrichment_status to enriched" do
      event = create(:push_event, enrichment_status: "pending")
      event.mark_enriched!
      expect(event.reload.enrichment_status).to eq("enriched")
    end
  end

  describe "#mark_enrichment_failed!" do
    it "transitions enrichment_status to failed" do
      event = create(:push_event, enrichment_status: "pending")
      event.mark_enrichment_failed!
      expect(event.reload.enrichment_status).to eq("failed")
    end
  end

  describe ".pending_enrichment" do
    it "returns only pending events" do
      pending_event  = create(:push_event, enrichment_status: "pending")
      enriched_event = create(:push_event, enrichment_status: "enriched")

      expect(described_class.pending_enrichment).to include(pending_event)
      expect(described_class.pending_enrichment).not_to include(enriched_event)
    end
  end

  describe ".awaiting_enrichment" do
    it "returns pending and failed events, not enriched" do
      pending_event = create(:push_event, enrichment_status: "pending", github_id: "p1")
      failed_event  = create(:push_event, enrichment_status: "failed", github_id: "f1")
      enriched      = create(:push_event, enrichment_status: "enriched", github_id: "e1")

      expect(described_class.awaiting_enrichment).to contain_exactly(pending_event, failed_event)
      expect(described_class.awaiting_enrichment).not_to include(enriched)
    end
  end
end
