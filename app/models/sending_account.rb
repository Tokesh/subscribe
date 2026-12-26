# frozen_string_literal: true

# The mail gem loads Net::SMTP only when it first sends, and SENDING_ERRORS needs its error classes.
require 'net/smtp'

# The account a user's sites send through: an SMTP server, or a Gmail account connected with Google OAuth
# (gmail_oauth), which sends through the Gmail API. All of a user's sites share it, and its daily limit.
class SendingAccount
  include Mongoid::Document
  include Mongoid::Timestamps
  include EncryptedField

  KINDS = %w[gmail smtp gmail_oauth].freeze
  # starttls requires the upgrade rather than falling back to plain text; none is for a local test server, so it
  # takes no login, which would cross the network in the clear. tls (implicit TLS) is port 465's, and only its.
  SECURITIES = %w[starttls tls none].freeze
  TLS_PORT = 465
  # Mail ports only, so the server can't be pointed at other services on its network. 1025 is Mailpit's.
  PORTS = [25, 465, 587, 1025, 2525].freeze
  GMAIL = { host: 'smtp.gmail.com', port: 587, security: 'starttls' }.freeze
  HOST = /\A[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?\z/
  # Errors that say something about the account or the server, rather than about one message.
  SENDING_ERRORS = [Net::SMTPError, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError,
                    OpenSSL::SSL::SSLError, IOError, GmailDelivery::Error, GoogleOauth::Error].freeze
  RECONNECT = 'Google stopped accepting the connection; connect Gmail again'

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
  # gmail_oauth only. The access token is a cache, so a long send doesn't ask Google for one per email.
  encrypted_field :refresh_token
  encrypted_field :access_token
  field :access_token_expires_at, type: Time
  # When Google stopped accepting the refresh token.
  field :disconnected_at, type: Time

  # One account per user for now; several would only need this index to go.
  belongs_to :user
  index({ user_id: 1 }, unique: true)

  before_validation :normalize
  before_validation :apply_gmail_preset, if: :gmail?

  validates :kind, inclusion: { in: KINDS }
  validates :from_address, presence: true, format: { with: Subscriber::EMAIL }
  validates :refresh_token, presence: true, if: :gmail_oauth?
  with_options unless: :gmail_oauth? do
    validates :security, inclusion: { in: SECURITIES }
    validates :port, inclusion: { in: PORTS, message: "must be one of #{PORTS.join(', ')}" }
    validates :host, presence: true, format: { with: HOST }
    validates :password, presence: true, if: -> { username.present? }
    validates :username, absence: { message: 'needs STARTTLS or TLS, or the password would be sent in the clear' },
                         if: -> { security == 'none' }
    validate :security_matches_port
  end

  def gmail?
    kind == 'gmail'
  end

  def gmail_oauth?
    kind == 'gmail_oauth'
  end

  # Whether email can go out through it: a login needs a password that can still be decrypted, and a connected
  # Gmail needs a readable refresh token that Google still accepts and the instance's OAuth client.
  def usable?
    return refresh_token.present? && !disconnected_at && GoogleOauth.configured? if gmail_oauth?

    username.blank? || password.present?
  end

  # Delivery options for ActionMailer: merged over the base smtp_settings, or naming the account for :gmail_api.
  def delivery_options
    gmail_oauth? ? { account_id: id.to_s } : smtp_settings
  end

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

  # Replaces whatever the account was with the Gmail account Google connected.
  def connect_gmail(grant)
    assign_attributes(kind: 'gmail_oauth', from_address: grant.email, refresh_token: grant.refresh_token,
                      access_token: grant.access_token, access_token_expires_at: grant.expires_at,
                      host: nil, username: nil, password_ciphertext: nil, disconnected_at: nil,
                      last_error: nil, last_error_at: nil, verified_at: nil)
  end

  def access_token_fresh?
    access_token.present? && access_token_expires_at&.after?(1.minute.from_now)
  end

  def cache_access_token!(token)
    set(access_token_ciphertext: self.class.encrypt_field(:access_token, token.access_token),
        access_token_expires_at: token.expires_at)
  end

  def disconnected!
    now = Time.current
    set(disconnected_at: now, last_error: RECONNECT, last_error_at: now)
    unset(:access_token_ciphertext, :access_token_expires_at)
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
