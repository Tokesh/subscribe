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

  it 'skips a reader who unsubscribed after the post was queued' do
    subscriber.unsubscribe!
    delivery.reload.deliver
    expect(ActionMailer::Base.deliveries).to be_empty
    expect(delivery).to have_attributes(skipped_at: be_present, skip_reason: 'unsubscribed')
  end

  it 'fails without sending when email is not configured, so the job retries' do
    allow(ActionMailer::Base).to receive(:perform_deliveries).and_return(false)
    expect { delivery.deliver }.to raise_error(Delivery::Unavailable)
    expect(delivery.reload.sent_at).to be_nil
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
    expect(delivery.reload.sent_at).to be_nil
  end
end
