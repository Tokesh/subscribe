# frozen_string_literal: true

class SendingAccountMailer < ApplicationMailer
  # Sent from the Sending page, to the user's own address, to check the account works.
  def test_email(account_id)
    account = SendingAccount.find(account_id)
    @route = account.gmail_oauth? ? 'the Gmail API' : "#{account.host}:#{account.port}"
    mail_through(account, from_name: 'Subscribe', to: account.user.email_address,
                          subject: 'Test email from Subscribe')
  end
end
