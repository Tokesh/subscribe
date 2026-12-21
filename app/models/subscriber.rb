# frozen_string_literal: true

# One email address subscribed to one site. Only the address and its state are stored.
class Subscriber
  include Mongoid::Document
  include Mongoid::Timestamps

  STATES = %w[pending confirmed unsubscribed].freeze
  EMAIL = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/
  # A pending address is not sent another confirmation sooner than this, so the form can't be used to flood an inbox.
  CONFIRMATION_INTERVAL = 10.minutes
  CONFIRMATION_LIFETIME = 7.days

  field :email, type: String
  field :state, type: String, default: 'pending'
  field :confirmation_sent_at, type: Time
  field :confirmed_at, type: Time
  field :unsubscribed_at, type: Time

  belongs_to :site

  index({ site_id: 1, email: 1 }, unique: true)
  index({ site_id: 1, state: 1 })

  validates :email, presence: true, length: { maximum: 254 }, format: { with: EMAIL }
  validates :email, uniqueness: { scope: :site_id }
  validates :state, inclusion: { in: STATES }

  scope :confirmed, -> { where(state: 'confirmed') }

  def self.normalize_email(value)
    value.to_s.strip.downcase
  end

  def self.find_signed(token, purpose:)
    id = Rails.application.message_verifier("subscriber-#{purpose}").verified(token)
    where(id: id).first if id
  end

  def email=(value)
    super(self.class.normalize_email(value))
  end

  # Starts or restarts the double opt-in. Returns true when a confirmation email should be sent.
  def request_confirmation!
    return false if confirmed?
    return false if pending? && persisted? && confirmation_sent_at&.after?(CONFIRMATION_INTERVAL.ago)

    self.state = 'pending'
    self.confirmation_sent_at = Time.current
    save!
  end

  def confirm!
    return true if confirmed?

    update!(state: 'confirmed', confirmed_at: Time.current, unsubscribed_at: nil)
  end

  def unsubscribe!
    return true if unsubscribed?

    update!(state: 'unsubscribed', unsubscribed_at: Time.current)
  end

  def confirmation_token
    Rails.application.message_verifier('subscriber-confirmation')
         .generate(id.to_s, expires_in: CONFIRMATION_LIFETIME)
  end

  def unsubscribe_token
    Rails.application.message_verifier('subscriber-unsubscribe').generate(id.to_s)
  end

  STATES.each do |value|
    define_method(:"#{value}?") { state == value }
  end
end
