# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin subscribers' do
  let(:auth) { { 'HTTP_AUTHORIZATION' => ActionController::HttpAuthentication::Basic.encode_credentials('admin', 'secret') } }
  let(:site) { create_site }

  before { stub_const('ENV', ENV.to_h.merge('ADMIN_PASSWORD' => 'secret')) }

  it 'filters by state and searches addresses' do
    create_subscriber(site: site, email: 'alice@example.test', state: 'confirmed')
    create_subscriber(site: site, email: 'bob@example.test', state: 'confirmed')
    create_subscriber(site: site, email: 'alina@example.test')
    get admin_site_subscribers_path(site, state: 'confirmed', q: 'AL'), headers: auth
    expect(response.body).to include('alice@example.test')
    expect(response.body).not_to include('bob@example.test', 'alina@example.test')
  end

  it 'treats the search as text, not a pattern' do
    create_subscriber(site: site, email: 'alice@example.test')
    get admin_site_subscribers_path(site, q: '.*'), headers: auth
    expect(response.body).to include('No subscribers')
  end

  it 'pages through subscribers' do
    stub_const('Admin::SubscribersController::PER_PAGE', 1)
    2.times { create_subscriber(site: site) }
    get admin_site_subscribers_path(site), headers: auth
    expect(response.body).to include('Next')
    get admin_site_subscribers_path(site, page: 2), headers: auth
    expect(response.body).to include('Previous')
    expect(response.body).not_to include('Next')
  end

  it 'exports CSV' do
    create_subscriber(site: site, email: 'alice@example.test', state: 'confirmed', confirmed_at: Time.utc(2026, 1, 2))
    get admin_site_subscribers_path(site, format: :csv), headers: auth
    expect(response.media_type).to eq('text/csv')
    expect(response.body.lines.last).to start_with('alice@example.test,confirmed,')
    expect(response.body.lines.last).to include('2026-01-02T00:00:00Z')
  end

  it 'deletes a subscriber with their deliveries' do
    subscriber = create_subscriber(site: site, state: 'confirmed')
    post = site.posts.create!(entry_id: '1', title: 'Hello', url: 'https://blog.example.test/1')
    Delivery.create!(post: post, subscriber: subscriber)
    delete admin_site_subscriber_path(site, subscriber), headers: auth
    expect(response).to redirect_to(admin_site_subscribers_path(site))
    expect(Subscriber.count).to eq(0)
    expect(Delivery.count).to eq(0)
  end
end
