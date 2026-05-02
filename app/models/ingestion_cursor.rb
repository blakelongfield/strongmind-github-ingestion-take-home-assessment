class IngestionCursor < ApplicationRecord
  DEFAULT_SOURCE = "github_public_events"
  DEFAULT_INTERVAL = 60 # seconds

  validates :source, presence: true, uniqueness: true

  def self.for_source(source = DEFAULT_SOURCE)
    find_or_create_by!(source: source) do |cursor|
      cursor.poll_interval_seconds = DEFAULT_INTERVAL
    end
  end
end
