class CreateRepoEnrichments < ActiveRecord::Migration[7.1]
  def change
    create_table :repo_enrichments do |t|
      t.string  :github_repo_id,  null: false
      t.string  :full_name,       null: false
      t.string  :description
      t.string  :language
      t.integer :stargazers_count
      t.integer :forks_count
      t.boolean :private,         null: false, default: false
      t.string  :default_branch
      t.string  :owner_login
      t.jsonb   :raw_payload,     null: false

      t.timestamps
    end

    add_index :repo_enrichments, :github_repo_id, unique: true
    add_index :repo_enrichments, :full_name
  end
end
