# frozen_string_literal: true

# A person who signs in to the admin pages. The owner is created on first run and there is only ever one.
class User
  include Mongoid::Document
  include Mongoid::Timestamps
  include ActiveModel::SecurePassword

  ROLES = %w[owner user].freeze
  MIN_PASSWORD_LENGTH = 12

  field :email_address, type: String
  field :password_digest, type: String
  field :role, type: String, default: 'user'

  has_secure_password
  has_many :sessions, dependent: :delete_all
  has_many :sites, dependent: :restrict_with_error
  has_one :sending_account, dependent: :destroy

  index({ email_address: 1 }, unique: true)
  # A second owner fails here, so two people finishing setup at the same moment can't both get in.
  index({ role: 1 }, unique: true, partial_filter_expression: { role: 'owner' })

  validates :email_address, presence: true, uniqueness: true, format: { with: Subscriber::EMAIL }
  validates :role, inclusion: { in: ROLES }
  validates :password, length: { minimum: MIN_PASSWORD_LENGTH }, allow_nil: true

  before_validation { self.email_address = self.class.normalize_email(email_address) }

  def self.normalize_email(email)
    email.to_s.strip.downcase.presence
  end

  # The user with this address and password, or nil. An unknown address costs as much time as a wrong password,
  # so the answer doesn't tell which addresses have accounts.
  def self.authenticate_by(email_address:, password:)
    user = where(email_address: normalize_email(email_address)).first
    return user if user&.authenticate(password.to_s)

    new(password: password.to_s) unless user
    nil
  end

  # Admins see instance-wide pages and every site. Today that is the owner.
  def admin?
    role == 'owner'
  end

  def self.owner
    where(role: 'owner').first
  end

  def self.setup_needed?
    !exists?(role: 'owner')
  end
end
