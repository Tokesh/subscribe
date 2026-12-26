# frozen_string_literal: true

class SubscriptionMailer < ApplicationMailer
  # The address doesn't exist: retrying won't help.
  rescue_from Net::SMTPFatalError, GmailDelivery::RejectedRecipient do |error|
    sending_failed(error) unless RejectedAddress.match?(error)

    Rails.logger.info('Confirmation email refused: no such address')
  end

  # Takes an ID rather than a record: the token is made when the email is sent, so it's never stored in the queue.
  def confirm(subscriber_id)
    @subscriber = Subscriber.where(id: subscriber_id).first
    return unless @subscriber&.pending?

    @site = @subscriber.site
    @url = confirmation_url(token: @subscriber.confirmation_token)
    mail_for_site(@site, to: @subscriber.email, subject: "Confirm your subscription to #{@site.name}")
  end
end
