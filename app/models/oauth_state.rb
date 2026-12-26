# frozen_string_literal: true

# The state of one trip to Google's OAuth screen: single-use, tied to the user who started it, and expiring.
# Kept in MongoDB rather than the cookie, so it works across processes and the browser holds nothing but the state.
class OauthState
  include Mongoid::Document

  LIFETIME = 10.minutes

  # Only a digest of the state is stored, like other tokens.
  field :state_digest, type: String
  # The PKCE verifier, sent with the code so that a stolen code alone is useless.
  field :code_verifier, type: String
  field :created_at, type: Time, default: -> { Time.current }

  belongs_to :user

  index({ state_digest: 1 }, unique: true)
  index({ created_at: 1 }, expire_after_seconds: LIFETIME.to_i)

  Issued = Data.define(:state, :code_challenge)

  def self.issue(user)
    state = SecureRandom.urlsafe_base64(32)
    verifier = SecureRandom.urlsafe_base64(48)
    create!(user: user, state_digest: digest(state), code_verifier: verifier)
    Issued.new(state: state, code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false))
  end

  # The verifier, once: the state is deleted as it is read. Nil for a state that is unknown, used, expired,
  # or another user's. TTL deletion runs about once a minute, so the age is checked too.
  def self.redeem(user, state)
    return if state.blank?

    where(user_id: user.id, state_digest: digest(state), :created_at.gt => LIFETIME.ago)
      .find_one_and_delete&.code_verifier
  end

  def self.digest(state)
    Digest::SHA256.hexdigest(state.to_s)
  end
end
