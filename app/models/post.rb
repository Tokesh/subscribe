# frozen_string_literal: true

# A feed entry. Each one is emailed at most once, and only if it was published after the site's baseline.
class Post
  include Mongoid::Document
  include Mongoid::Timestamps

  STATES = %w[skipped pending sending sent].freeze

  field :entry_id, type: String
  field :title, type: String
  field :url, type: String
  field :summary, type: String
  field :published_at, type: Time
  field :state, type: String, default: 'pending'
  # When the fan-out job was queued. A pending post without it was recorded just before a crash.
  field :queued_at, type: Time
  field :sent_at, type: Time
  # Kept on the post, so the history stays when subscribers and their deliveries are deleted later.
  field :recipients_count, type: Integer
  field :sent_count, type: Integer, default: 0

  belongs_to :site
  has_many :deliveries, dependent: :delete_all

  index({ site_id: 1, entry_id: 1 }, unique: true)

  # Posts whose fan-out was never queued. Recent ones may still be about to be.
  scope :stranded, -> { where(state: 'pending', queued_at: nil, :created_at.lt => 5.minutes.ago) }

  validates :entry_id, :title, :url, presence: true
  validates :state, inclusion: { in: STATES }

  def queue_fanout
    PostFanoutJob.perform_later(id.to_s)
    update!(queued_at: Time.current)
  end
end
