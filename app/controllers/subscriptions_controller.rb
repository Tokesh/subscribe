# frozen_string_literal: true

# Receives the subscribe form posted from a site's pages.
class SubscriptionsController < ApplicationController
  # The form is posted from another origin and carries no CSRF token; double opt-in protects addresses instead.
  skip_forgery_protection only: :create
  rate_limit to: 10, within: 1.minute, only: :create, with: lambda {
    render plain: 'Too many requests, please try again later.', status: :too_many_requests
  }

  before_action :load_site, :refuse_when_busy

  # Responds the same way whatever the address's state, so the form doesn't reveal who is subscribed.
  def create
    # A honeypot field people don't see; bots fill it in.
    return render :pending if params[:website].present?

    @subscriber = @site.subscribers.find_or_initialize_by(email: Subscriber.normalize_email(params[:email]))
    return render :invalid, status: :unprocessable_content unless @subscriber.valid?

    subscribe
    render :pending
  end

  private

  def load_site
    @site = Site.find_by(slug: params[:site_id])
    @return_url = @site.return_url(params[:return_to])
  end

  def refuse_when_busy
    render :busy, status: :too_many_requests if @site.confirmation_quota_reached?
  end

  def subscribe
    SubscriptionMailer.confirm(@subscriber.id.to_s).deliver_later if @subscriber.request_confirmation!
  rescue Mongo::Error::OperationFailure => e
    raise unless e.code == 11_000 # A concurrent request created the same subscriber.
  end
end
