# frozen_string_literal: true

# One failed sign-in or setup attempt, kept in MongoDB rather than the cache so that the limits hold across
# processes and servers. MongoDB deletes each one after WINDOW.
class FailedAttempt
  include Mongoid::Document

  WINDOW = 1.hour

  field :key, type: String
  field :created_at, type: Time, default: -> { Time.current }

  index({ key: 1, created_at: 1 })
  index({ created_at: 1 }, expire_after_seconds: WINDOW.to_i)

  def self.record!(key)
    create!(key: key)
  end

  # TTL deletion runs about once a minute, so the count also filters by time.
  def self.exceeded?(key, limit)
    where(key: key, :created_at.gt => WINDOW.ago).count >= limit
  end
end
