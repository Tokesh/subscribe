# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SendingAccountMailer do
  let(:user) { create_user(email_address: 'owner@example.test') }

  describe '#test_email' do
    it 'names the SMTP server it came through' do
      account = create_sending_account(user: user)
      mail = described_class.test_email(account.id.to_s)
      expect(mail.text_part.decoded).to include('came through smtp.example.test:587.')
    end

    context 'with a connected Gmail' do
      include_context 'with a Google OAuth client'

      it 'says it came through the Gmail API' do
        account = create_gmail_connection(user: user)
        mail = described_class.test_email(account.id.to_s)
        expect(mail.text_part.decoded).to include('came through the Gmail API.')
      end

      it 'asks to connect Gmail again, not for a password, once Google stopped accepting it' do
        account = create_gmail_connection(user: user, disconnected_at: Time.current)
        expect { described_class.test_email(account.id.to_s).deliver_now }
          .to raise_error(Delivery::Unavailable, SendingAccount::RECONNECT)
      end
    end
  end
end
