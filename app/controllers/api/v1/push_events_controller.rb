module Api
  module V1
    class PushEventsController < ApplicationController
      def index
        events = PushEvent.order(created_at: :desc).limit(50)
        render json: events.as_json(except: :raw_payload)
      end

      def show
        event = PushEvent.find(params[:id])
        render json: event
      rescue ActiveRecord::RecordNotFound
        render json: { error: "Not found" }, status: :not_found
      end
    end
  end
end
