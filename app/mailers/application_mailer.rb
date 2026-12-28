# frozen_string_literal: true

# Every email goes through a user's sending account: a site's email through its owner's.
class ApplicationMailer < ActionMailer::Base
  layout 'mailer'

  after_deliver { @sending_account&.clear_error! }
  rescue_from(*SendingAccount::SENDING_ERRORS) { |error| sending_failed(error) }

  private

  # The site's name as the sender name, the owner's address and SMTP server.
  def mail_for_site(site, **)
    mail_through(site.sending_account, from_name: site.name, **)
  end

  def mail_through(account, from_name: nil, **)
    raise Delivery::Unavailable, 'No sending account is set up' unless account
    raise Delivery::Unavailable, unusable_message(account) unless account.usable?

    @sending_account = account
    mail(from: email_address_with_name(account.from_address, from_name), **delivery_through(account), **)
  end

  # A connected Gmail sends through the Gmail API, but only where the app really sends (production's :smtp):
  # development and test keep their email local, as they do for SMTP accounts.
  def delivery_through(account)
    options = { delivery_method_options: account.delivery_options }
    options[:delivery_method] = :gmail_api if account.gmail_oauth? && delivery_method == :smtp
    options
  end

  def unusable_message(account)
    account.gmail_oauth? ? SendingAccount::RECONNECT : "The sending account's password can't be read; enter it again"
  end

  # Shown on the account's page. A refused recipient says nothing about the account.
  def sending_failed(error)
    @sending_account&.record_error!(error) unless RejectedAddress.match?(error)
    raise error
  end
end
