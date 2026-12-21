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
  field :sent_at, type: Time

  belongs_to :site
  has_many :deliveries, dependent: :delete_all

  index({ site_id: 1, entry_id: 1 }, unique: true)

  validates :entry_id, :title, :url, presence: true
  validates :state, inclusion: { in: STATES }
end
