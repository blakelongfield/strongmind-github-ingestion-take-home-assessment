class CreateActorEnrichments < ActiveRecord::Migration[7.1]
  def change
    create_table :actor_enrichments do |t|
      t.string  :login,       null: false
      t.integer :github_user_id
      t.string  :name
      t.string  :company
      t.string  :location
      t.string  :avatar_url
      t.integer :public_repos
      t.integer :followers
      t.jsonb   :raw_payload, null: false

      t.timestamps
    end

    add_index :actor_enrichments, :login, unique: true
  end
end
