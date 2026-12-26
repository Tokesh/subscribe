# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Delivery do
  let(:site) { create_site }
  let(:post) do
    site.posts.create!(entry_id: 'e1', title: 'New post', url: 'https://blog.example.test/new.html',
                       summary: 'A short summary.')
  end
  let(:subscriber) { create_subscriber(site: site, state: 'confirmed') }
  let(:delivery) { described_class.create!(post: post, subscriber: subscriber) }

  it 'emails the post once' do
    2.times { delivery.deliver }
    expect(ActionMailer::Base.deliveries.size).to eq(1)
    expect(delivery.reload.sent_at).to be_present
  end

  it 'counts the email on the post, so the count stays when the subscriber is deleted' do
    delivery.deliver
    subscriber.destroy
    expect(post.reload.sent_count).to eq(1)
  end

  it 'does not send while another job is sending it, and retries' do
    delivery.set(sending_at: 1.minute.ago)
    expect { delivery.deliver }.to raise_error(Delivery::InProgress)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it 'returns without sending when another job has just sent it' do
    stale = described_class.find(delivery.id)
    delivery.set(sending_at: Time.current, sent_at: Time.current)
    stale.deliver
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it 'sends when the job holding it died' do
    delivery.set(sending_at: (Delivery::SEND_LEASE + 1.minute).ago)
    delivery.deliver
    expect(ActionMailer::Base.deliveries.size).to eq(1)
  end

  it 'lets only one of two jobs running at once send it' do
    other_job = described_class.find(delivery.id)
    allow(PostMailer).to receive(:new_post).and_wrap_original do |original, *args|
      expect { other_job.deliver }.to raise_error(Delivery::InProgress)
      original.call(*args)
    end
    delivery.deliver
    expect(ActionMailer::Base.deliveries.size).to eq(1)
  end

  it 'skips a reader who unsubscribed after the post was queued' do
    subscriber.unsubscribe!
    delivery.reload.deliver
    expect(ActionMailer::Base.deliveries).to be_empty
    expect(delivery).to have_attributes(skipped_at: be_present, skip_reason: 'unsubscribed')
  end

  it 'fails without sending while the owner has no sending account, so the job retries' do
    delivery
    site.sending_account.destroy
    expect { delivery.reload.deliver }.to raise_error(Delivery::Unavailable)
    expect(delivery.reload).to have_attributes(sent_at: nil, sending_at: nil)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "records a sending error on the owner's account, and clears it once an email goes out" do
    account = site.sending_account
    allow(Mail::TestMailer).to receive(:new).and_wrap_original do |original, settings|
      original.call(settings).tap { |mailer| allow(mailer).to receive(:deliver!).and_raise(Net::SMTPAuthenticationError, "535 5.7.8 Username and Password not accepted\nmore") }
    end
    expect { delivery.deliver }.to raise_error(Net::SMTPAuthenticationError)
    expect(account.reload.last_error).to eq('535 5.7.8 Username and Password not accepted')
    allow(Mail::TestMailer).to receive(:new).and_call_original
    delivery.reload.deliver
    expect(account.reload.last_error).to be_nil
  end

  it 'gives up on an address that the server refuses for good' do
    allow(PostMailer).to receive(:new_post).and_raise(Net::SMTPFatalError, '550-5.1.1 No such user')
    delivery.deliver
    expect(delivery.reload).to have_attributes(sent_at: nil, skip_reason: 'rejected')
  end

  it 'retries when the account is over its sending limit' do
    allow(PostMailer).to receive(:new_post).and_raise(Net::SMTPFatalError, '550-5.4.5 Daily sending limit exceeded')
    expect { delivery.deliver }.to raise_error(Net::SMTPFatalError)
    expect(delivery.reload.skipped_at).to be_nil
  end

  it 'stays unsent when sending fails, so the job retries' do
    allow(PostMailer).to receive(:new_post).and_raise(Net::SMTPServerBusy, 'busy')
    expect { delivery.deliver }.to raise_error(Net::SMTPServerBusy)
    expect(delivery.reload).to have_attributes(sent_at: nil, sending_at: nil)
  end

  context 'with a connected Gmail, where the app really sends' do
    include_context 'with a Google OAuth client'

    let(:site) { create_site(user: user) }
    let(:user) { create_user.tap { |owner| create_gmail_connection(user: owner) } }

    around do |example|
      original = ActionMailer::Base.delivery_method
      ActionMailer::Base.delivery_method = :smtp
      example.run
    ensure
      ActionMailer::Base.delivery_method = original
    end

    it 'sends through the Gmail API as the site' do
      stub = stub_gmail_send
      delivery.deliver
      expect(stub.with do |request|
        Base64.urlsafe_decode64(JSON.parse(request.body)['raw']).include?('From: Test Blog <blog@gmail.com>')
      end).to have_been_requested
      expect(delivery.reload.sent_at).to be_present
    end

    it 'gives up on an address that Gmail refuses' do
      stub_gmail_send(status: 400, message: 'Invalid To header')
      delivery.deliver
      expect(delivery.reload.skip_reason).to eq('rejected')
      expect(site.sending_account.reload.last_error).to be_nil
    end

    it "records Gmail's daily limit on the account and retries" do
      stub_gmail_send(status: 429, message: 'Daily user sending limit exceeded.')
      expect { delivery.deliver }.to raise_error(GmailDelivery::Error)
      expect(site.sending_account.reload.last_error).to eq('Gmail answered 429: Daily user sending limit exceeded.')
      expect(delivery.reload.skipped_at).to be_nil
    end
  end

  context 'with a connected Gmail in test' do
    include_context 'with a Google OAuth client'

    it 'keeps the email local' do
      create_gmail_connection(user: create_user(role: 'user', email_address: 'g@example.test')).tap do |account|
        site.update!(user: account.user)
      end
      delivery.deliver
      expect(ActionMailer::Base.deliveries.last.delivery_method).to be_a(Mail::TestMailer)
    end
  end
end
