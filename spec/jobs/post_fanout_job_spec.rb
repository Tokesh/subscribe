# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PostFanoutJob do
  let(:site) { create_site }
  let(:post) { site.posts.create!(entry_id: 'e1', title: 'New post', url: 'https://blog.example.test/new.html') }

  it 'queues one delivery per confirmed subscriber' do
    confirmed = create_subscriber(site: site, state: 'confirmed')
    create_subscriber(site: site, state: 'pending')
    create_subscriber(site: site, state: 'unsubscribed')
    create_subscriber(state: 'confirmed') # Another site.
    described_class.perform_now(post.id.to_s)
    expect(post.deliveries.pluck(:subscriber_id)).to eq([confirmed.id])
    expect(post.reload).to have_attributes(state: 'sent', sent_at: be_present)
    expect(PostDeliveryJob).to have_been_enqueued.once
  end

  it 'can run again after a crash without queuing duplicates' do
    create_subscriber(site: site, state: 'confirmed')
    described_class.perform_now(post.id.to_s)
    post.update!(state: 'sending')
    described_class.perform_now(post.id.to_s)
    expect(post.deliveries.count).to eq(1)
    expect(PostDeliveryJob).to have_been_enqueued.once
  end

  it 'does nothing for a skipped post' do
    post.update!(state: 'skipped')
    create_subscriber(site: site, state: 'confirmed')
    described_class.perform_now(post.id.to_s)
    expect(post.deliveries.count).to eq(0)
  end
end
