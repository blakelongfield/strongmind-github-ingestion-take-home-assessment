class PushEvent < ApplicationRecord
  ENRICHMENT_STATUSES = %w[pending enriched failed].freeze

  validates :github_id,    presence: true, uniqueness: true
  validates :repo_id,      presence: true
  validates :repo_name,    presence: true
  validates :push_id,      presence: true
  validates :ref,          presence: true
  validates :head,         presence: true
  validates :before,       presence: true
  validates :actor_login,  presence: true
  validates :raw_payload,  presence: true
  validates :enrichment_status, inclusion: { in: ENRICHMENT_STATUSES }

  scope :pending_enrichment, -> { where(enrichment_status: "pending") }
  scope :failed_enrichment,  -> { where(enrichment_status: "failed") }
  # Pending plus failed so transient errors can be retried by the next enrichment pass.
  scope :awaiting_enrichment, -> { where(enrichment_status: %w[pending failed]) }

  def mark_enriched!
    update!(enrichment_status: "enriched")
  end

  def mark_enrichment_failed!
    update!(enrichment_status: "failed")
  end
end
