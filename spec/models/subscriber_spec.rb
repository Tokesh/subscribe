# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Subscriber do
  let(:site) { create_site }

  it 'normalizes the email address' do
    expect(site.subscribers.new(email: '  Reader@Example.TEST ').email).to eq('reader@example.test')
  end

  it 'rejects invalid addresses' do
    expect(site.subscribers.new(email: 'not an email')).not_to be_valid
  end

  it 'allows the same address on two sites' do
    create_subscriber(site: site, email: 'reader@example.test')
    expect(create_site.subscribers.new(email: 'reader@example.test')).to be_valid
  end

  describe '#request_confirmation!' do
    it 'saves a new subscriber as pending' do
      subscriber = site.subscribers.new(email: 'reader@example.test')
      expect(subscriber.request_confirmation!).to be(true)
      expect(subscriber.reload).to have_attributes(state: 'pending', confirmation_sent_at: be_present)
    end

    it 'does not send again within the interval' do
      subscriber = create_subscriber(site: site, confirmation_sent_at: 1.minute.ago)
      expect(subscriber.request_confirmation!).to be(false)
    end

    it 'sends again after the interval' do
      subscriber = create_subscriber(site: site, confirmation_sent_at: 11.minutes.ago)
      expect(subscriber.request_confirmation!).to be(true)
    end

    it 'does nothing for a confirmed subscriber' do
      subscriber = create_subscriber(site: site, state: 'confirmed')
      expect(subscriber.request_confirmation!).to be(false)
      expect(subscriber.reload).to be_confirmed
    end

    it 'restarts the opt-in for an unsubscribed address' do
      subscriber = create_subscriber(site: site, state: 'unsubscribed', confirmation_sent_at: 1.minute.ago)
      expect(subscriber.request_confirmation!).to be(true)
      expect(subscriber.reload).to be_pending
    end
  end

  describe 'tokens' do
    let(:subscriber) { create_subscriber(site: site) }

    it 'finds a subscriber by confirmation token' do
      expect(described_class.find_signed(subscriber.confirmation_token, purpose: 'confirmation')).to eq(subscriber)
    end

    it 'does not accept an unsubscribe token for confirmation' do
      expect(described_class.find_signed(subscriber.unsubscribe_token, purpose: 'confirmation')).to be_nil
    end

    it 'expires confirmation tokens' do
      token = subscriber.confirmation_token
      travel 8.days do
        expect(described_class.find_signed(token, purpose: 'confirmation')).to be_nil
      end
    end

    it 'keeps unsubscribe tokens valid' do
      token = subscriber.unsubscribe_token
      travel 5.years do
        expect(described_class.find_signed(token, purpose: 'unsubscribe')).to eq(subscriber)
      end
    end

    it 'rejects tampered tokens' do
      expect(described_class.find_signed("#{subscriber.unsubscribe_token}x", purpose: 'unsubscribe')).to be_nil
    end
  end
end
