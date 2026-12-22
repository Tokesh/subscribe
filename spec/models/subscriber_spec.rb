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

  it 'accepts bare addresses only, so each inbox has one spelling' do
    ['1<reader@example.test>', '(1)reader@example.test', 'reader@example.test(1)', 'a,reader@example.test',
     'reader@localhost', 'reader@-example.test'].each do |email|
      expect(site.subscribers.new(email: email)).not_to be_valid, email
    end
    expect(site.subscribers.new(email: "o'reader+blog@mail.example.test")).to be_valid
  end

  it 'allows the same address on two sites' do
    create_subscriber(site: site, email: 'reader@example.test')
    expect(create_site.subscribers.new(email: 'reader@example.test')).to be_valid
  end

  describe '.mailbox_of' do
    it 'drops a +tag' do
      expect(described_class.mailbox_of('Reader+blog@Example.test')).to eq('reader@example.test')
    end

    it 'drops dots and the googlemail.com domain in Gmail addresses' do
      expect(described_class.mailbox_of('r.ead.er+x@googlemail.com')).to eq('reader@gmail.com')
    end

    it 'keeps dots elsewhere' do
      expect(described_class.mailbox_of('r.eader@example.test')).to eq('r.eader@example.test')
    end
  end

  it 'stores the mailbox' do
    expect(create_subscriber(site: site, email: 'reader+1@example.test').mailbox).to eq('reader@example.test')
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
      subscriber = create_subscriber(site: site, confirmation_sent_at: 6.minutes.ago, confirmation_count: 1)
      expect(subscriber.request_confirmation!).to be(true)
      expect(subscriber.reload.confirmation_count).to eq(2)
    end

    it 'stops after the maximum number of confirmation emails' do
      subscriber = create_subscriber(site: site, confirmation_sent_at: 1.day.ago,
                                     confirmation_count: Subscriber::MAX_CONFIRMATIONS)
      expect(subscriber.request_confirmation!).to be(false)
    end

    it 'starts over once the last confirmation link has expired' do
      subscriber = create_subscriber(site: site, confirmation_sent_at: (Subscriber::CONFIRMATION_LIFETIME + 1.hour).ago,
                                     confirmation_count: Subscriber::MAX_CONFIRMATIONS)
      expect(subscriber.request_confirmation!).to be(true)
      expect(subscriber.reload.confirmation_count).to eq(1)
    end

    context 'with another spelling of the same inbox' do
      it 'does not send within the interval' do
        create_subscriber(site: site, email: 'reader+1@example.test', confirmation_sent_at: 1.minute.ago)
        expect(site.subscribers.new(email: 'reader+2@example.test').request_confirmation!).to be(false)
      end

      it 'counts the emails sent to every spelling together' do
        create_subscriber(site: site, email: 'reader+1@example.test', confirmation_sent_at: 1.day.ago,
                          confirmation_count: 3)
        subscriber = create_subscriber(site: site, email: 'reader@example.test', confirmation_sent_at: 1.day.ago,
                                       confirmation_count: 1)
        expect(subscriber.request_confirmation!).to be(false)
      end

      it 'ignores spellings whose links have expired' do
        create_subscriber(site: site, email: 'reader+1@example.test', confirmation_sent_at: 4.days.ago,
                          confirmation_count: Subscriber::MAX_CONFIRMATIONS)
        expect(site.subscribers.new(email: 'reader@example.test').request_confirmation!).to be(true)
      end

      it 'ignores spellings that are no longer pending' do
        create_subscriber(site: site, email: 'reader+1@example.test', state: 'unsubscribed',
                          confirmation_sent_at: 1.minute.ago, confirmation_count: Subscriber::MAX_CONFIRMATIONS)
        expect(site.subscribers.new(email: 'reader@example.test').request_confirmation!).to be(true)
      end

      it 'ignores other sites' do
        create_subscriber(email: 'reader+1@example.test', confirmation_sent_at: 1.minute.ago)
        expect(site.subscribers.new(email: 'reader@example.test').request_confirmation!).to be(true)
      end
    end

    it 'does nothing for a confirmed subscriber' do
      subscriber = create_subscriber(site: site, state: 'confirmed')
      expect(subscriber.request_confirmation!).to be(false)
      expect(subscriber.reload).to be_confirmed
    end

    it 'restarts the opt-in for an unsubscribed address' do
      subscriber = create_subscriber(site: site, state: 'unsubscribed', confirmation_sent_at: 1.minute.ago,
                                     confirmation_count: Subscriber::MAX_CONFIRMATIONS)
      expect(subscriber.request_confirmation!).to be(true)
      expect(subscriber.reload).to have_attributes(state: 'pending', confirmation_count: 1)
    end
  end

  describe '.delete_expired_pending' do
    it 'deletes addresses that never confirmed, with their deliveries' do
      expired = create_subscriber(site: site, confirmation_sent_at: 31.days.ago)
      post = site.posts.create!(entry_id: '1', title: 'Post', url: 'https://blog.example.test/1')
      Delivery.create!(post: post, subscriber: expired)
      expect(described_class.delete_expired_pending).to eq(1)
      expect(described_class.where(id: expired.id)).not_to exist
      expect(Delivery.count).to eq(0)
    end

    it 'keeps recent pending, confirmed and unsubscribed addresses' do
      kept = [create_subscriber(site: site, confirmation_sent_at: 29.days.ago),
              create_subscriber(site: site, state: 'confirmed', confirmation_sent_at: 60.days.ago),
              create_subscriber(site: site, state: 'unsubscribed', confirmation_sent_at: 60.days.ago)]
      expect(described_class.delete_expired_pending).to eq(0)
      expect(described_class.count).to eq(kept.size)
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
      travel 4.days do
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
