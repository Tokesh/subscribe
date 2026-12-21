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
    expect(delivery.skipped_at).to be_present
  end

  it 'fails without sending when email is not configured, so the job retries' do
    allow(ActionMailer::Base).to receive(:perform_deliveries).and_return(false)
    expect { delivery.deliver }.to raise_error(Delivery::Unavailable)
    expect(delivery.reload.sent_at).to be_nil
  end

  it 'stays unsent when sending fails, so the job retries' do
    allow(PostMailer).to receive(:new_post).and_raise(Net::SMTPServerBusy, 'busy')
    expect { delivery.deliver }.to raise_error(Net::SMTPServerBusy)
    expect(delivery.reload.sent_at).to be_nil
  end
end
