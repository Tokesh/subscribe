# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SubscriptionMailer do
  it 'sends from the site name' do
    subscriber = create_subscriber
    mail = described_class.confirm(subscriber.id.to_s)
    expect(mail[:from].display_names).to eq(['Test Blog'])
  end

  it 'says how long the link works' do
    mail = described_class.confirm(create_subscriber.id.to_s)
    bodies = [mail.text_part, mail.html_part].map { |part| part.body.decoded }
    expect(bodies).to all(include('The link works for 3 days.'))
  end

  it 'gives up only on an address that the server refuses for good, and records the other errors' do
    subscriber = create_subscriber
    message = described_class.confirm(subscriber.id.to_s)
    smtp = message.message.delivery_method
    allow(smtp).to receive(:deliver!).and_raise(Net::SMTPFatalError, '550 5.1.1 No such user')
    expect { message.deliver_now }.not_to raise_error
    expect(subscriber.site.sending_account.reload.last_error).to be_nil
    allow(smtp).to receive(:deliver!).and_raise(Net::SMTPFatalError, '550 5.4.5 Limit exceeded')
    expect { message.deliver_now }.to raise_error(Net::SMTPFatalError)
    expect(subscriber.site.sending_account.reload.last_error).to eq('550 5.4.5 Limit exceeded')
  end

  it 'gives up on an address that Gmail refuses' do
    subscriber = create_subscriber
    message = described_class.confirm(subscriber.id.to_s)
    allow(message.message.delivery_method).to receive(:deliver!)
      .and_raise(GmailDelivery::RejectedRecipient, 'Gmail answered 400: Invalid To header')
    expect { message.deliver_now }.not_to raise_error
    expect(subscriber.site.sending_account.reload.last_error).to be_nil
  end

  it 'waits for a sending account, so the job retries' do
    subscriber = create_subscriber
    subscriber.site.sending_account.destroy
    expect { described_class.confirm(subscriber.id.to_s).deliver_now }.to raise_error(Delivery::Unavailable)
  end

  it "waits when the account's password can't be read" do
    subscriber = create_subscriber
    subscriber.site.sending_account.set(password_ciphertext: 'not readable')
    expect { described_class.confirm(subscriber.id.to_s).deliver_now }
      .to raise_error(Delivery::Unavailable, /enter it again/)
  end

  it 'sends nothing once the subscriber is confirmed' do
    subscriber = create_subscriber(state: 'confirmed')
    expect(described_class.confirm(subscriber.id.to_s).message).to be_a(ActionMailer::Base::NullMail)
  end
end
