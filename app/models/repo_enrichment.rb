class RepoEnrichment < ApplicationRecord
  validates :github_repo_id, presence: true, uniqueness: true
  validates :full_name,      presence: true
  validates :raw_payload,    presence: true
end
