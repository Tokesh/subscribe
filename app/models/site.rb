# frozen_string_literal: true

# A website whose readers can subscribe to new posts by email. It belongs to the user who registered it.
class Site
  include Mongoid::Document
  include Mongoid::Timestamps

  SLUG = /\A[a-z0-9][a-z0-9-]*\z/

  field :slug, type: String
  field :name, type: String
  field :url, type: String
  field :feed_url, type: String
  # Origins allowed to link back from confirmation pages, e.g. https://code.dblock.org.
  field :origins, type: Array, default: []
  # Conditional GET state, so an unchanged feed costs one small request.
  field :feed_etag, type: String
  field :feed_last_modified, type: String
  field :feed_checked_at, type: Time
  field :feed_error, type: String
  # When the feed was first read. Entries in that first read, or dated well before it, are never emailed.
  field :baseline_at, type: Time

  belongs_to :user
  has_many :subscribers, dependent: :restrict_with_error
  has_many :posts, dependent: :restrict_with_error

  index({ slug: 1 }, unique: true)
  index({ user_id: 1 })

  validates :slug, presence: true, format: { with: SLUG }, uniqueness: true
  validates :name, :url, :feed_url, presence: true
  validate :urls_are_http

  before_validation { self.origins = ([origin_of(url)] + origins.map { |o| origin_of(o) }).compact.uniq }
  before_update :restart_feed, if: :feed_url_changed?

  # The sites a user may see and manage: every site for an admin, their own for anyone else.
  # Admin pages find sites only through this, so the rule lives in one place.
  def self.visible_to(user)
    user.admin? ? all : where(user_id: user.id)
  end

  # Email for the site goes through its owner's account.
  def sending_account
    user&.sending_account
  end

  def can_send?
    sending_account&.usable? || false
  end

  def to_param
    slug
  end

  # The origins one per line, for the admin form.
  def origins_text
    origins.join("\n")
  end

  def origins_text=(value)
    self.origins = value.to_s.split(/[\s,]+/).reject(&:empty?)
  end

  # A ceiling on confirmation emails per site and hour, set above the busiest real hour.
  # It stops a flood of sign-ups for many addresses, from many IPs, from hurting the sender's reputation.
  def self.confirmations_per_hour
    ENV.fetch('CONFIRMATIONS_PER_HOUR', 100).to_i
  end

  def confirmation_quota_reached?
    ConfirmationRecord.where(site_id: id, :requested_at.gte => 1.hour.ago).count >= self.class.confirmations_per_hour
  end

  # Returns the URL when it belongs to one of the site's origins, so it can be offered as a link back.
  def return_url(candidate)
    candidate if candidate.present? && origins.include?(origin_of(candidate))
  end

  private

  # Another feed may list the same posts under other IDs: read it like a new site's, without emailing its entries.
  def restart_feed
    assign_attributes(baseline_at: nil, feed_etag: nil, feed_last_modified: nil, feed_error: nil)
  end

  def origin_of(value)
    uri = URI.parse(value.to_s)
    return unless %w[http https].include?(uri.scheme) && uri.host.present?

    port = uri.port == uri.default_port ? '' : ":#{uri.port}"
    "#{uri.scheme}://#{uri.host.downcase}#{port}"
  rescue URI::InvalidURIError
    nil
  end

  def urls_are_http
    %i[url feed_url].each do |attribute|
      errors.add(attribute, 'must be an http(s) URL') if self[attribute].present? && !origin_of(self[attribute])
    end
  end
end
