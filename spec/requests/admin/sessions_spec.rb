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

  it 'refuses a wrong password and counts it for that address, and for that address from that IP' do
    sign_in_as(user, password: 'wrong password')
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Wrong email address or password.')
    expect(FailedAttempt.pluck(:key)).to contain_exactly(FailedAttempt.sign_in_key(user.email_address),
                                                         FailedAttempt.sign_in_key(user.email_address, '127.0.0.1'))
  end

  it 'answers an unknown address the same way' do
    post admin_session_path, params: { email_address: 'nobody@example.test', password: Auth::PASSWORD }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Wrong email address or password.')
  end

  it 'stops after too many failures for an address from one IP' do
    10.times { sign_in_as(user, password: 'wrong password') }
    sign_in_as(user)
    expect(response).to have_http_status(:too_many_requests)
    expect(user.sessions.count).to eq(0)
  end

  it 'still lets the owner in from another IP' do
    10.times { sign_in_as(user, password: 'wrong password') }
    post admin_session_path, params: { email_address: user.email_address, password: Auth::PASSWORD },
                             env: { 'REMOTE_ADDR' => '198.51.100.7' }
    expect(user.sessions.count).to eq(1)
  end

  it 'stops after too many failures for an address from any IP' do
    100.times { FailedAttempt.record!(FailedAttempt.sign_in_key(user.email_address)) }
    post admin_session_path, params: { email_address: user.email_address, password: Auth::PASSWORD },
                             env: { 'REMOTE_ADDR' => '198.51.100.7' }
    expect(response).to have_http_status(:too_many_requests)
  end

  it 'signs out a browser left unused for the idle timeout' do
    sign_in_as(user)
    travel(Session::IDLE_TIMEOUT + 1.minute)
    get admin_root_path
    expect(response).to redirect_to(new_admin_session_path)
  end

  it 'keeps a browser in use signed in past the idle timeout' do
    sign_in_as(user)
    travel(Session::IDLE_TIMEOUT - 1.day)
    get admin_root_path
    travel(Session::IDLE_TIMEOUT - 1.day)
    get admin_root_path
    expect(response).to have_http_status(:ok)
  end

  it 'ends the session cookie with the idle timeout rather than never' do
    freeze_time
    sign_in_as(user)
    cookie = Array(response.headers['Set-Cookie']).grep(/\Asession_id=/).first
    expect(cookie).to include("expires=#{Session::IDLE_TIMEOUT.from_now.httpdate}")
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
