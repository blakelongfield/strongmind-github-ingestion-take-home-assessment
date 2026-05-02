class CreateIngestionCursors < ActiveRecord::Migration[7.1]
  def change
    # Tracks the last successfully ingested github event ID per source,
    # enabling restart-safe / idempotent polling (Extension B).
    create_table :ingestion_cursors do |t|
      t.string  :source,          null: false, default: "github_public_events"
      t.string  :last_event_id    # highest github_id seen in last successful poll
      t.string  :etag             # GitHub ETag for conditional GET (304 optimization)
      t.integer :poll_interval_seconds, null: false, default: 60

      t.timestamps
    end

    add_index :ingestion_cursors, :source, unique: true
  end
end
