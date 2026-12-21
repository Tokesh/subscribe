# frozen_string_literal: true

class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch('MAIL_FROM', 'subscribe@example.com') }
  layout 'mailer'

  private

  def from_site(site)
    email_address_with_name(ENV.fetch('MAIL_FROM', 'subscribe@example.com'), site.name)
  end
end
