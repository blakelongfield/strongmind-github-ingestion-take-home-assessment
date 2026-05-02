# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2024_01_01_000004) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "actor_enrichments", force: :cascade do |t|
    t.string "avatar_url"
    t.string "company"
    t.datetime "created_at", null: false
    t.integer "followers"
    t.integer "github_user_id"
    t.string "location"
    t.string "login", null: false
    t.string "name"
    t.integer "public_repos"
    t.jsonb "raw_payload", null: false
    t.datetime "updated_at", null: false
    t.index ["login"], name: "index_actor_enrichments_on_login", unique: true
  end

  create_table "ingestion_cursors", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "etag"
    t.string "last_event_id"
    t.integer "poll_interval_seconds", default: 60, null: false
    t.string "source", default: "github_public_events", null: false
    t.datetime "updated_at", null: false
    t.index ["source"], name: "index_ingestion_cursors_on_source", unique: true
  end

  create_table "push_events", force: :cascade do |t|
    t.string "actor_login", null: false
    t.string "before", null: false
    t.datetime "created_at", null: false
    t.string "enrichment_status", default: "pending", null: false
    t.string "github_id", null: false
    t.string "head", null: false
    t.string "push_id", null: false
    t.jsonb "raw_payload", null: false
    t.string "ref", null: false
    t.string "repo_id", null: false
    t.string "repo_name", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_login"], name: "index_push_events_on_actor_login"
    t.index ["created_at"], name: "index_push_events_on_created_at"
    t.index ["enrichment_status"], name: "index_push_events_on_enrichment_status"
    t.index ["github_id"], name: "index_push_events_on_github_id", unique: true
    t.index ["repo_id"], name: "index_push_events_on_repo_id"
  end

  create_table "repo_enrichments", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "default_branch"
    t.string "description"
    t.integer "forks_count"
    t.string "full_name", null: false
    t.string "github_repo_id", null: false
    t.string "language"
    t.string "owner_login"
    t.boolean "private", default: false, null: false
    t.jsonb "raw_payload", null: false
    t.integer "stargazers_count"
    t.datetime "updated_at", null: false
    t.index ["full_name"], name: "index_repo_enrichments_on_full_name"
    t.index ["github_repo_id"], name: "index_repo_enrichments_on_github_repo_id", unique: true
  end
end
