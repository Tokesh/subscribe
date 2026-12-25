# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin sites' do
  let(:auth) { { 'HTTP_AUTHORIZATION' => ActionController::HttpAuthentication::Basic.encode_credentials('admin', 'secret') } }

  before { stub_const('ENV', ENV.to_h.merge('ADMIN_PASSWORD' => 'secret')) }

  it 'does not exist without a password' do
    stub_const('ENV', ENV.to_h.except('ADMIN_PASSWORD'))
    get admin_root_path, headers: auth
    expect(response).to have_http_status(:not_found)
  end

  it 'asks for credentials' do
    get admin_root_path
    expect(response).to have_http_status(:unauthorized)
    get admin_root_path, headers: {
      'HTTP_AUTHORIZATION' => ActionController::HttpAuthentication::Basic.encode_credentials('admin', 'wrong')
    }
    expect(response).to have_http_status(:unauthorized)
  end

  it 'lists sites with subscriber counts and failed jobs' do
    site = create_site(name: 'My Blog')
    2.times { create_subscriber(site: site, state: 'confirmed') }
    get admin_root_path, headers: auth
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('My Blog', '>2</a>', '0 queued, 0 failed')
    expect(response.headers['Cache-Control']).to eq('no-store')
  end

  it 'puts each subscriber count under its own heading' do
    site = create_site
    2.times { create_subscriber(site: site, state: 'confirmed') }
    create_subscriber(site: site, state: 'pending')
    get admin_root_path, headers: auth
    expect(response.body.scan(%r{<th>(\w+)</th>}).flatten).to start_with('Site', 'Confirmed', 'Pending', 'Unsubscribed')
    expect(response.body.scan(%r{state=(\w+)">(\d+)</a>})).to eq([%w[confirmed 2], %w[pending 1], %w[unsubscribed 0]])
  end

  it 'adds a site' do
    post admin_sites_path, headers: auth, params: { site: {
      slug: 'blog', name: 'My Blog', url: 'https://blog.example.test', feed_url: 'https://blog.example.test/feed.xml',
      origins_text: 'https://www.example.test'
    } }
    expect(response).to redirect_to(admin_site_path('blog'))
    expect(Site.find_by(slug: 'blog').origins).to eq(%w[https://blog.example.test https://www.example.test])
  end

  it 'shows errors for an invalid site' do
    post admin_sites_path, headers: auth, params: { site: { slug: 'Bad Slug', name: '' } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Name can&#39;t be blank')
  end

  it 'keeps the slug when editing' do
    site = create_site
    patch admin_site_path(site), headers: auth, params: { site: { name: 'Renamed', slug: 'other' } }
    expect(site.reload).to have_attributes(name: 'Renamed', slug: site.slug)
  end

  it 'shows a site with its posts and deliveries' do
    site = create_site
    site.posts.create!(entry_id: '1', title: 'Hello', url: 'https://blog.example.test/1', state: 'sent',
                       recipients_count: 1, sent_count: 1)
    get admin_site_path(site), headers: auth
    expect(response.body).to include('Hello', '1 of 1', "site: #{site.slug}")
  end

  it 'checks the feed now' do
    site = create_site
    stub_request(:get, site.feed_url).to_return(status: 500)
    post check_admin_site_path(site), headers: auth
    follow_redirect!(headers: auth)
    expect(response.body).to include('Feed check failed')
  end
end
