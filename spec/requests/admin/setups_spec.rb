# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin setup' do
  let(:suffix) { Rails.application.secret_key_base.last(8) }
  let(:account) do
    { email_address: 'Owner@Example.test', password: Auth::PASSWORD, password_confirmation: Auth::PASSWORD }
  end

  def set_up(secret_suffix: suffix, user: account)
    post admin_setup_path, params: { secret_suffix: secret_suffix, user: user }
  end

  it 'leads to setup while there is no account' do
    get admin_root_path
    expect(response).to redirect_to(new_admin_setup_path)
    get new_admin_session_path
    expect(response).to redirect_to(new_admin_setup_path)
    get new_admin_setup_path
    expect(response.body).to include('Last 8 characters of SECRET_KEY_BASE')
  end

  it 'creates the owner, signs them in and closes setup' do
    set_up
    expect(response).to redirect_to(admin_root_path)
    expect(User.owner).to have_attributes(email_address: 'owner@example.test')
    get admin_root_path
    expect(response).to have_http_status(:ok)
    get new_admin_setup_path
    expect(response).to have_http_status(:not_found)
  end

  it 'gives sites added from the console before setup to the owner' do
    site = Site.new(slug: 'early', name: 'Early', url: 'https://early.example.test',
                    feed_url: 'https://early.example.test/feed.xml')
    site.save!(validate: false)
    set_up
    expect(site.reload.user).to eq(User.owner)
  end

  it 'refuses the wrong characters and counts the attempt' do
    set_up(secret_suffix: suffix.reverse)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('last 8 characters')
    expect(User.count).to eq(0)
    expect(FailedAttempt.where(key: 'setup').count).to eq(1)
  end

  it 'shows account errors without counting an attempt' do
    set_up(user: account.merge(password_confirmation: 'something else'))
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Password confirmation doesn&#39;t match')
    expect(FailedAttempt.count).to eq(0)
  end

  it 'refuses an account without a password confirmation' do
    set_up(user: account.except(:password_confirmation))
    expect(response).to have_http_status(:unprocessable_content)
    expect(User.count).to eq(0)
  end

  it 'stops after too many wrong attempts from anyone, even with the right characters' do
    10.times { FailedAttempt.record!('setup') }
    set_up
    expect(response).to have_http_status(:too_many_requests)
    expect(User.count).to eq(0)
  end

  it 'answers not found when someone else finished setup at the same moment' do
    allow(User).to receive(:setup_needed?).and_return(true)
    create_user(role: 'owner')
    set_up(user: account.merge(email_address: 'second@example.test'))
    expect(response).to have_http_status(:not_found)
    expect(User.count).to eq(1)
  end

  it 'keeps the characters and the password out of the log' do
    log = StringIO.new
    allow(Rails.logger).to receive(:info) { |message = nil, &block| log.puts(message || block&.call) }
    set_up
    expect(log.string).to include('[FILTERED]')
    expect(log.string).not_to include(suffix, Auth::PASSWORD)
  end
end
