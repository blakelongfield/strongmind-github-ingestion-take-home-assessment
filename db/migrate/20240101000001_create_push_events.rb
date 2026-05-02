class CreatePushEvents < ActiveRecord::Migration[7.1]
  def change
    create_table :push_events do |t|
      # GitHub's own unique ID for the event — used for idempotency
      t.string :github_id, null: false

      # Structured queryable fields (Story 2)
      t.string :repo_id,   null: false  # repository identifier (numeric GitHub repo ID)
      t.string :repo_name, null: false  # e.g. "owner/repo"
      t.string :push_id,   null: false  # payload.push_id
      t.string :ref,       null: false  # e.g. "refs/heads/main"
      t.string :head,      null: false  # head commit SHA
      t.string :before,    null: false  # before commit SHA
      t.string :actor_login, null: false

      # Enrichment state
      t.string :enrichment_status, null: false, default: "pending"
                                   # pending | enriched | failed

      # Raw payload for audit/debug (Story 2)
      t.jsonb :raw_payload, null: false

      t.timestamps
    end

    add_index :push_events, :github_id, unique: true
    add_index :push_events, :repo_id
    add_index :push_events, :actor_login
    add_index :push_events, :enrichment_status
    add_index :push_events, :created_at
  end
end
