require "rails_helper"

RSpec.describe "GET /api/v1/push_events", type: :request do
  describe "index" do
    before { create_list(:push_event, 3) }

    it "returns 200" do
      get "/api/v1/push_events"
      expect(response).to have_http_status(:ok)
    end

    it "returns an array of events" do
      get "/api/v1/push_events"
      json = JSON.parse(response.body)
      expect(json).to be_an(Array)
      expect(json.size).to eq(3)
    end

    it "includes structured fields" do
      get "/api/v1/push_events"
      event = JSON.parse(response.body).first
      %w[github_id repo_id repo_name push_id ref head before actor_login].each do |field|
        expect(event).to have_key(field)
      end
    end
  end

  describe "show" do
    let!(:event) { create(:push_event) }

    it "returns the event including raw_payload" do
      get "/api/v1/push_events/#{event.id}"
      json = JSON.parse(response.body)
      expect(json["github_id"]).to eq(event.github_id)
      expect(json["raw_payload"]).to be_a(Hash)
    end

    it "returns 404 for unknown id" do
      get "/api/v1/push_events/999999"
      expect(response).to have_http_status(:not_found)
    end
  end
end
