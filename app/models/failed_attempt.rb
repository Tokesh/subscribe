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

  # Sign-in failures are counted per address and client IP, and per address alone. Digests, so neither the
  # address nor the IP is stored with the attempts.
  def self.sign_in_key(email_address, ip = nil)
    key = "sign-in:#{digest(User.normalize_email(email_address).to_s)}"
    ip ? "#{key}:#{digest(ip)}" : key
  end

  # Forgets an address's sign-in failures from every IP, for example once its password was reset.
  def self.clear_sign_in!(email_address)
    where(key: /\A#{Regexp.escape(sign_in_key(email_address))}(?::|\z)/).delete_all
  end

  def self.digest(value)
    Digest::SHA256.hexdigest(value.to_s)
  end
  private_class_method :digest

  def self.record!(key)
    create!(key: key)
  end

  # TTL deletion runs about once a minute, so the count also filters by time.
  def self.exceeded?(key, limit)
    where(key: key, :created_at.gt => WINDOW.ago).count >= limit
  end
end
