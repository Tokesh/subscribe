# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin sessions' do
  let!(:user) { create_user(email_address: 'owner@example.test') }

  it 'asks to sign in and returns to the page asked for' do
    get admin_sites_path
    expect(response).to redirect_to(new_admin_session_path)
    post admin_session_path, params: { email_address: ' OWNER@example.test ', password: Auth::PASSWORD }
    expect(response).to redirect_to(admin_sites_url)
  end

  it 'sets a signed, http-only session cookie' do
    sign_in_as(user)
    expect(Array(response.headers['Set-Cookie']).grep(/\Asession_id=/).first).to match(/httponly/i)
    expect(user.sessions.count).to eq(1)
  end

  it 'refuses a wrong password and counts it for that address' do
    sign_in_as(user, password: 'wrong password')
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Wrong email address or password.')
    expect(FailedAttempt.count).to eq(1)
  end

  it 'answers an unknown address the same way' do
    post admin_session_path, params: { email_address: 'nobody@example.test', password: Auth::PASSWORD }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Wrong email address or password.')
  end

  it 'stops after too many failures for an address' do
    10.times { sign_in_as(user, password: 'wrong password') }
    sign_in_as(user)
    expect(response).to have_http_status(:too_many_requests)
    expect(user.sessions.count).to eq(0)
  end

  it 'signs out' do
    sign_in_as(user)
    delete admin_session_path
    expect(response).to redirect_to(new_admin_session_path)
    expect(user.sessions.count).to eq(0)
    get admin_root_path
    expect(response).to redirect_to(new_admin_session_path)
  end

  it 'signs out a browser whose session was deleted' do
    sign_in_as(user)
    user.sessions.delete_all
    get admin_root_path
    expect(response).to redirect_to(new_admin_session_path)
  end
end
