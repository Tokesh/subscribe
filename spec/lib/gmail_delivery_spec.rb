# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GmailDelivery do
  include_context 'with a Google OAuth client'

  let(:account) { create_gmail_connection(user: create_user) }
  let(:mail) { Mail.new(from: 'blog@gmail.com', to: 'reader@example.test', subject: 'Hi', body: 'Hello') }

  def deliver
    described_class.new(account_id: account.id.to_s).deliver!(mail)
  end

  it 'sends the encoded message with the cached access token' do
    stub = stub_gmail_send
    deliver
    expect(stub.with(headers: { 'Authorization' => 'Bearer access-1' }) do |request|
      Base64.urlsafe_decode64(JSON.parse(request.body)['raw']).include?('Subject: Hi')
    end).to have_been_requested
    expect(a_request(:post, GoogleOauth::TOKEN_URL)).not_to have_been_made
  end

  it 'refreshes an access token that has run out, and keeps the new one' do
    account.set(access_token_expires_at: 30.seconds.from_now)
    stub_google_token(body: { access_token: 'access-2', expires_in: 3599 })
    stub = stub_gmail_send
    deliver
    expect(stub.with(headers: { 'Authorization' => 'Bearer access-2' })).to have_been_requested
    expect(account.reload.access_token).to eq('access-2')
  end

  it 'refreshes once when Gmail turns the cached token down' do
    stub_google_token(body: { access_token: 'access-2', expires_in: 3599 })
    stub_request(:post, GmailDelivery::SEND_URL).with(headers: { 'Authorization' => 'Bearer access-1' })
                                                .to_return(status: 401)
    stub = stub_request(:post, GmailDelivery::SEND_URL).with(headers: { 'Authorization' => 'Bearer access-2' })
    deliver
    expect(stub).to have_been_requested
  end

  it 'marks the account disconnected when Google no longer accepts the refresh token' do
    account.set(access_token_expires_at: 1.minute.ago)
    stub_google_token(status: 400, body: { error: 'invalid_grant' })
    expect { deliver }.to raise_error(Delivery::Unavailable, SendingAccount::RECONNECT)
    expect(account.reload).to have_attributes(disconnected_at: be_present, last_error: SendingAccount::RECONNECT,
                                              access_token: nil, usable?: false)
  end

  it 'tells a refused recipient from other errors' do
    stub_gmail_send(status: 400, message: 'Invalid To header')
    expect { deliver }.to raise_error(GmailDelivery::RejectedRecipient, 'Gmail answered 400: Invalid To header')
  end

  it 'raises an error that can be retried at the daily limit' do
    stub_gmail_send(status: 429, message: 'Daily user sending limit exceeded.')
    expect { deliver }.to raise_error(GmailDelivery::Error, 'Gmail answered 429: Daily user sending limit exceeded.')
  end

  it 'raises an error that can be retried when Gmail does not answer' do
    stub_request(:post, GmailDelivery::SEND_URL).to_raise(Errno::ECONNRESET)
    expect { deliver }.to raise_error(GmailDelivery::Error, "Gmail didn't answer: Errno::ECONNRESET")
  end

  it 'reports a non-JSON error' do
    stub_request(:post, GmailDelivery::SEND_URL).to_return(status: 502, body: '<html>')
    expect { deliver }.to raise_error(GmailDelivery::Error, 'Gmail answered 502')
  end
end
