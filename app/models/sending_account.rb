# frozen_string_literal: true

# The mail gem loads Net::SMTP only when it first sends, and SMTP_ERRORS needs its error classes.
require 'net/smtp'

# The SMTP account a user's sites send through. All of a user's sites share it, and its daily limit.
class SendingAccount
  include Mongoid::Document
  include Mongoid::Timestamps
  include EncryptedField

  KINDS = %w[gmail smtp].freeze
  # starttls requires the upgrade rather than falling back to plain text; none is for a local test server, so it
  # takes no login, which would cross the network in the clear. tls (implicit TLS) is port 465's, and only its.
  SECURITIES = %w[starttls tls none].freeze
  TLS_PORT = 465
  # Mail ports only, so the server can't be pointed at other services on its network. 1025 is Mailpit's.
  PORTS = [25, 465, 587, 1025, 2525].freeze
  GMAIL = { host: 'smtp.gmail.com', port: 587, security: 'starttls' }.freeze
  HOST = /\A[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?\z/
  # Errors that say something about the account or the server, rather than about one message.
  SMTP_ERRORS = [Net::SMTPError, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError,
                 OpenSSL::SSL::SSLError, IOError].freeze

  field :kind, type: String, default: 'gmail'
  field :host, type: String
  field :port, type: Integer, default: 587
  field :security, type: String, default: 'starttls'
  field :username, type: String
  field :from_address, type: String
  encrypted_field :password
  field :last_error, type: String
  field :last_error_at, type: Time
  # When a test email last went through.
  field :verified_at, type: Time

  # One account per user for now; several would only need this index to go.
  belongs_to :user
  index({ user_id: 1 }, unique: true)

  before_validation :normalize
  before_validation :apply_gmail_preset, if: :gmail?

  validates :kind, inclusion: { in: KINDS }
  validates :security, inclusion: { in: SECURITIES }
  validates :port, inclusion: { in: PORTS, message: "must be one of #{PORTS.join(', ')}" }
  validates :host, presence: true, format: { with: HOST }
  validates :from_address, presence: true, format: { with: Subscriber::EMAIL }
  validates :password, presence: true, if: -> { username.present? }
  validates :username, absence: { message: 'needs STARTTLS or TLS, or the password would be sent in the clear' },
                       if: -> { security == 'none' }
  validate :security_matches_port

  def gmail?
    kind == 'gmail'
  end

  # Whether email can go out through it: a login needs a password that can still be decrypted.
  def usable?
    username.blank? || password.present?
  end

  # Delivery options for ActionMailer, merged over the base smtp_settings.
  def smtp_settings
    settings = { address: host, port: port, enable_starttls: security == 'starttls', enable_starttls_auto: false,
                 tls: security == 'tls' }
    settings.merge!(user_name: username, password: password, authentication: :plain) if username.present?
    settings
  end

  def record_error!(error)
    set(last_error: error.message.to_s.lines.first.to_s.strip.truncate(200), last_error_at: Time.current)
  end

  # Writes only when there was an error, so a long send doesn't update the account for every email.
  def clear_error!
    unset(:last_error, :last_error_at) if last_error
  end

  def verified!
    set(verified_at: Time.current)
    clear_error!
  end

  private

  def normalize
    self.host = trimmed(host)&.downcase
    self.from_address = trimmed(from_address)&.downcase
    self.username = trimmed(username)
  end

  def trimmed(value)
    value.to_s.strip.presence
  end

  # A Gmail account sends from its own address, which is also the login. Google shows app passwords in groups
  # of four letters, and people paste the spaces too.
  def apply_gmail_preset
    assign_attributes(GMAIL)
    self.username = from_address
    self.password = password.gsub(/\s+/, '') if password&.match?(/\s/)
  end

  # Implicit TLS on any other port, or anything else on 465, can never connect.
  def security_matches_port
    if port == TLS_PORT && security != 'tls'
      errors.add(:security, "must be TLS on port #{TLS_PORT}")
    elsif port != TLS_PORT && security == 'tls'
      errors.add(:security, "can be TLS only on port #{TLS_PORT}; use STARTTLS on port #{port}")
    end
  end
end
