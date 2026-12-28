# frozen_string_literal: true

# Connected Gmail accounts send through the Gmail API (see ApplicationMailer#delivery_through).
# to_prepare, because GmailDelivery is reloadable in development.
Rails.application.config.to_prepare do
  ActionMailer::Base.add_delivery_method :gmail_api, GmailDelivery
end
