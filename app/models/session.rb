# frozen_string_literal: true

# A signed-in browser. Deleting it signs that browser out, and so does not using it for IDLE_TIMEOUT:
# MongoDB then deletes it.
class Session
  include Mongoid::Document
  include Mongoid::Timestamps

  IDLE_TIMEOUT = 30.days
  # last_seen_at is written at most this often, so browsing the admin doesn't write on every request.
  SEEN_INTERVAL = 1.day

  field :ip_address, type: String
  field :user_agent, type: String
  field :last_seen_at, type: Time, default: -> { Time.current }

  belongs_to :user

  index({ user_id: 1 })
  index({ last_seen_at: 1 }, expire_after_seconds: IDLE_TIMEOUT.to_i)

  # TTL deletion runs about once a minute, so lookups also filter by time. Sessions from before last_seen_at
  # existed don't match, so those browsers sign in once more.
  scope :active, -> { where(:last_seen_at.gt => IDLE_TIMEOUT.ago) }

  def seen_recently?
    last_seen_at&.after?(SEEN_INTERVAL.ago) || false
  end

  def seen!
    set(last_seen_at: Time.current)
  end
end
