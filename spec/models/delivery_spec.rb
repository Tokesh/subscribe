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
end
