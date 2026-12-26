# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Subscriptions' do
  let(:site) { create_site(url: 'https://blog.example.test') }

  def subscribe(**params)
    post site_subscriptions_path(site), params: { email: 'Reader@Example.test' }.merge(params)
  end

  it 'creates a pending subscriber' do
    perform_enqueued_jobs { subscribe }
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Check your email')
    expect(site.subscribers.first).to have_attributes(email: 'reader@example.test', state: 'pending')
  end

  it "says sign-ups aren't open while the owner has no sending account" do
    site.sending_account.destroy
    perform_enqueued_jobs { subscribe }
    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).to include("Sign-ups for Test Blog aren't open yet")
    expect(site.subscribers.count).to eq(0)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it 'emails a confirmation link' do
    perform_enqueued_jobs { subscribe }
    mail = ActionMailer::Base.deliveries.last
    expect(mail.to).to eq(['reader@example.test'])
    expect(mail.subject).to eq('Confirm your subscription to Test Blog')
    expect(mail.text_part.body.decoded).to match(%r{http://example.com/confirm\?token=\S+})
  end

  it 'answers the same for an address that is already confirmed, without sending email' do
    create_subscriber(site: site, email: 'reader@example.test', state: 'confirmed')
    perform_enqueued_jobs { subscribe }
    expect(response.body).to include('Check your email')
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it 'does not send a second confirmation right away' do
    perform_enqueued_jobs { 2.times { subscribe } }
    expect(ActionMailer::Base.deliveries.size).to eq(1)
  end

  it 'does not send to the same inbox under another spelling right away' do
    perform_enqueued_jobs { ['reader@gmail.com', 'r.eader+1@googlemail.com'].each { |email| subscribe(email: email) } }
    expect(response.body).to include('Check your email')
    expect(ActionMailer::Base.deliveries.map(&:to)).to eq([['reader@gmail.com']])
  end

  it 'counts every sign-up that sends an email towards the hourly ceiling' do
    perform_enqueued_jobs { subscribe }
    expect(ConfirmationRecord.where(site_id: site.id).count).to eq(1)
  end

  it 'refuses new sign-ups once the site reaches its hourly ceiling' do
    stub_const('ENV', ENV.to_h.merge('CONFIRMATIONS_PER_HOUR' => '1'))
    ConfirmationRecord.create!(site: site)
    perform_enqueued_jobs { subscribe }
    expect(response).to have_http_status(:too_many_requests)
    expect(response.body).to include('Try again later')
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it 'ignores the form when the honeypot is filled in' do
    subscribe(website: 'https://spam.test')
    expect(response.body).to include('Check your email')
    expect(site.subscribers.count).to eq(0)
    expect(enqueued_jobs).to be_empty
  end

  it 'refuses a client past its hourly limit' do
    allow(SubscriptionsController.cache_store).to receive(:increment) { |key, *| key.include?(':hour:') ? 31 : 1 }
    subscribe
    expect(response).to have_http_status(:too_many_requests)
    expect(site.subscribers.count).to eq(0)
  end

  it 'answers normally when a concurrent request creates the same subscriber' do
    allow(SubscriptionMailer).to receive(:confirm)
    allow_any_instance_of(Subscriber).to receive(:request_confirmation!).and_wrap_original do |original| # rubocop:disable RSpec/AnyInstance
      Subscriber.collection.insert_one(site_id: site.id, email: 'reader@example.test', state: 'pending')
      original.call
    end
    subscribe
    expect(response).to have_http_status(:ok)
    expect(SubscriptionMailer).not_to have_received(:confirm)
  end

  it 'rejects an invalid address' do
    subscribe(email: 'nope')
    expect(response).to have_http_status(:unprocessable_content)
    expect(site.subscribers.count).to eq(0)
  end

  it 'links back to the page the form was on' do
    subscribe(return_to: 'https://blog.example.test/2026/post.html')
    expect(response.body).to include('href="https://blog.example.test/2026/post.html"')
  end

  it 'does not link back to another site' do
    subscribe(return_to: 'https://evil.test/')
    expect(response.body).not_to include('evil.test')
    expect(response.body).to include('href="https://blog.example.test"')
  end

  context 'with forgery protection, as in production' do
    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    let(:cross_site) { { 'Origin' => 'https://blog.example.test', 'Sec-Fetch-Site' => 'cross-site' } }

    it 'accepts the form posted from the site' do
      post site_subscriptions_path(site), params: { email: 'reader@example.test' }, headers: cross_site
      expect(response).to have_http_status(:ok)
      expect(site.subscribers.count).to eq(1)
    end

    it 'accepts one-click unsubscribe posted by a mail provider' do
      subscriber = create_subscriber(site: site, state: 'confirmed')
      post unsubscribe_path(token: subscriber.unsubscribe_token), headers: cross_site,
                                                                  params: { 'List-Unsubscribe' => 'One-Click' }
      expect(subscriber.reload).to be_unsubscribed
    end

    it 'still protects the confirm button' do
      subscriber = create_subscriber(site: site)
      post confirmation_path(token: subscriber.confirmation_token), headers: cross_site
      expect(response).to have_http_status(:unprocessable_content)
      expect(subscriber.reload).to be_pending
    end
  end

  it 'answers 404 for an unknown site' do
    post site_subscriptions_path('missing'), params: { email: 'reader@example.test' }
    expect(response).to have_http_status(:not_found)
  end
end
