# frozen_string_literal: true

class PostMailer < ApplicationMailer
  def new_post(delivery_id)
    delivery = Delivery.find(delivery_id)
    @post = delivery.post
    @site = @post.site
    @unsubscribe_url = unsubscribe_url(delivery.subscriber.unsubscribe_token)
    list_headers
    mail(to: delivery.subscriber.email, from: from_site(@site), subject: @post.title)
  end

  private

  # One-click unsubscribe (RFC 8058); Gmail and Yahoo require it for bulk mail.
  def list_headers
    headers['List-Unsubscribe'] = "<#{@unsubscribe_url}>"
    headers['List-Unsubscribe-Post'] = 'List-Unsubscribe=One-Click'
    headers['List-Id'] = "#{@site.name} <#{@site.slug}.#{default_url_options[:host]}>"
  end
end
