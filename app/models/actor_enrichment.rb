class ActorEnrichment < ApplicationRecord
  validates :login,       presence: true, uniqueness: true
  validates :raw_payload, presence: true
end
