# frozen_string_literal: true

# One email address subscribed to one site. Only the address and its state are stored.
class Subscriber
  include Mongoid::Document
  include Mongoid::Timestamps

  STATES = %w[pending confirmed unsubscribed].freeze
  # A bare address with a domain name. Display names and comments, such as `1<a@example.com>`, are refused:
  # mail to them goes to the same inbox, which would get around the limits on confirmation emails below.
  DOMAIN_LABEL = /[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?/
  EMAIL = %r{\A[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@(?:#{DOMAIN_LABEL}\.)+#{DOMAIN_LABEL}\z}
  # Limits on confirmation emails to one inbox, so the form can't be used to flood it: at most MAX_CONFIRMATIONS
  # with a link that still works, CONFIRMATION_INTERVAL apart. They count every spelling of the inbox together,
  # see Mailbox. Once every link sent has expired, the count starts over, so nobody is locked out for long.
  CONFIRMATION_INTERVAL = 5.minutes
  MAX_CONFIRMATIONS = 4
  CONFIRMATION_LIFETIME = 3.days
  # Addresses that never confirmed are deleted this long after their last confirmation email,
  # and unsubscribed ones this long after they unsubscribed: subscribing again needs a new confirmation anyway.
  PENDING_RETENTION = 30.days
  UNSUBSCRIBED_RETENTION = 30.days

  field :email, type: String
  # The inbox the address delivers to, for the limits on confirmation emails.
  field :mailbox, type: String
  field :state, type: String, default: 'pending'
  field :confirmation_sent_at, type: Time
  field :confirmation_count, type: Integer, default: 0
  field :confirmed_at, type: Time
  field :unsubscribed_at, type: Time

  belongs_to :site
  has_many :deliveries, dependent: :delete_all

  index({ site_id: 1, email: 1 }, unique: true)
  index({ site_id: 1, state: 1 })
  index({ state: 1, confirmation_sent_at: 1 })
  index({ state: 1, unsubscribed_at: 1 })
  index({ site_id: 1, mailbox: 1 })

  validates :email, presence: true, length: { maximum: 254 }, format: { with: EMAIL }
  validates :email, uniqueness: { scope: :site_id }
  validates :state, inclusion: { in: STATES }

  before_validation { self.mailbox = Mailbox.of(email) }
  # Counts towards the site's hourly ceiling.
  after_save -> { ConfirmationRecord.create!(site_id: site_id) }, if: :confirmation_count_increased?

  scope :confirmed, -> { where(state: 'confirmed') }
  scope :stale, lambda {
    any_of({ state: 'pending', :confirmation_sent_at.lt => PENDING_RETENTION.ago },
           { state: 'unsubscribed', :unsubscribed_at.lt => UNSUBSCRIBED_RETENTION.ago })
  }

  def self.normalize_email(value)
    value.to_s.strip.downcase
  end

  # The subscriber's ID when the token is genuine, whether or not the subscriber still exists.
  def self.signed_id(token, purpose:)
    Rails.application.message_verifier("subscriber-#{purpose}").verified(token)
  end

  def self.find_signed(token, purpose:)
    id = signed_id(token, purpose: purpose)
    where(id: id).first if id
  end

  # Deletes addresses that never confirmed or unsubscribed a while ago, with their deliveries.
  # Returns how many were deleted. An address confirmed in the meantime is kept.
  def self.delete_stale
    stale.only(:_id).each_slice(500).sum do |batch|
      ids = batch.map(&:id)
      deleted = stale.where(:_id.in => ids).delete_all
      Delivery.where(:subscriber_id.in => ids - where(:_id.in => ids).pluck(:_id)).delete_all
      deleted
    end
  end

  def email=(value)
    super(self.class.normalize_email(value))
  end

  # Starts or restarts the double opt-in. Returns true when a confirmation email should be sent.
  def request_confirmation!
    return false if confirmed? || inbox_subscribed?
    return false unless confirmation_allowed?

    self.confirmation_count = 0 unless pending? && persisted? && links_live?
    self.state = 'pending'
    self.confirmation_sent_at = Time.current
    self.confirmation_count += 1
    save!
  end

  # Only a pending address can be confirmed: a link from an earlier email must not undo an unsubscribe.
  def confirm!
    return true if confirmed?
    return false unless pending?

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

  # Counts the confirmation emails to this inbox, under any spelling, whose links still work.
  # An address that is not pending, this one included, starts over.
  def confirmation_allowed?
    waiting = self.class.where(site_id: site_id, mailbox: Mailbox.of(email), state: 'pending',
                               :confirmation_sent_at.gt => CONFIRMATION_LIFETIME.ago)
    waiting.sum(:confirmation_count) < MAX_CONFIRMATIONS &&
      !waiting.exists?(:confirmation_sent_at.gt => CONFIRMATION_INTERVAL.ago)
  end

  STATES.each do |value|
    define_method(:"#{value}?") { state == value }
  end

  private

  # Another spelling of the same inbox is already subscribed: a second one would get every post twice.
  def inbox_subscribed?
    self.class.exists?(site_id: site_id, mailbox: Mailbox.of(email), state: 'confirmed')
  end

  # Whether the last confirmation email's link still works.
  def links_live?
    confirmation_sent_at&.after?(CONFIRMATION_LIFETIME.ago)
  end

  def confirmation_count_increased?
    confirmation_count.positive? && previous_changes.key?('confirmation_sent_at')
  end
end
