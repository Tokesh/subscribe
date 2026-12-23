# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SubscriberCleanupJob do
  it 'deletes expired pending and long unsubscribed subscribers' do
    create_subscriber(confirmation_sent_at: 31.days.ago)
    create_subscriber(state: 'unsubscribed', unsubscribed_at: 31.days.ago)
    described_class.perform_now
    expect(Subscriber.count).to eq(0)
  end

  it 'is scheduled daily' do
    expect(Rails.application.config.x.recurring_jobs[:SubscriberCleanupJob]).to eq(1.day)
  end
end
