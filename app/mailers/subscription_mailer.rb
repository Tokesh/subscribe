# frozen_string_literal: true

class SubscriptionMailer < ApplicationMailer
  # Takes an ID rather than a record: the token is made when the email is sent, so it's never stored in the queue.
  def confirm(subscriber_id)
    @subscriber = Subscriber.where(id: subscriber_id).first
    return unless @subscriber&.pending?

    @site = @subscriber.site
    @url = confirmation_url(@subscriber.confirmation_token)
    mail(to: @subscriber.email, from: from_site(@site), subject: "Confirm your subscription to #{@site.name}")
  end
end
