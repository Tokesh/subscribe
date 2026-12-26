# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SendingAccount do
  let(:user) { create_user }

  it 'fills in Gmail settings from the address' do
    account = described_class.create!(user: user, kind: 'gmail', from_address: ' Me@Gmail.com ',
                                      password: 'app password', host: 'ignored.example.test', port: 25,
                                      security: 'none')
    expect(account).to have_attributes(host: 'smtp.gmail.com', port: 587, security: 'starttls',
                                       username: 'me@gmail.com', from_address: 'me@gmail.com')
  end

  it 'checks the server, the port, the address and the password' do
    account = described_class.new(user: user, kind: 'smtp', host: 'bad host', port: 27_017, security: 'plain',
                                  from_address: 'nope', username: 'me')
    expect(account).not_to be_valid
    expect(account.errors.attribute_names).to include(:host, :port, :security, :from_address, :password)
  end

  it 'removes the spaces Google shows in an app password' do
    account = described_class.create!(user: user, kind: 'gmail', from_address: 'me@gmail.com',
                                      password: ' abcd efgh ijkl mnop ')
    expect(account.reload.password).to eq('abcdefghijklmnop')
  end

  it 'refuses a login without STARTTLS or TLS' do
    account = described_class.new(user: user, kind: 'smtp', host: 'smtp.example.test', port: 25, security: 'none',
                                  from_address: 'blog@example.test', username: 'me', password: 'secret')
    expect(account).not_to be_valid
    expect(account.errors[:username]).to include(/sent in the clear/)
  end

  it 'refuses port 465 without TLS' do
    account = create_sending_account(user: user)
    account.port = 465
    expect(account).not_to be_valid
    expect(account.errors[:security]).to eq(['must be TLS on port 465'])
  end

  it 'refuses TLS on a port other than 465' do
    account = create_sending_account(user: user)
    account.security = 'tls'
    expect(account).not_to be_valid
    expect(account.errors[:security]).to include(/only on port 465/)
  end

  it 'allows TLS on port 465' do
    account = create_sending_account(user: user, port: 465, security: 'tls')
    expect(account).to be_valid
  end

  it 'allows a server without a login' do
    account = described_class.new(user: user, kind: 'smtp', host: 'mailpit', port: 1025, security: 'none',
                                  from_address: 'blog@example.test')
    expect(account).to be_valid
    expect(account).to be_usable
    expect(account.smtp_settings).to eq(address: 'mailpit', port: 1025, enable_starttls: false,
                                        enable_starttls_auto: false, tls: false)
  end

  it 'turns security into SMTP settings' do
    account = create_sending_account(user: user)
    expect(account.smtp_settings).to include(enable_starttls: true, tls: false, authentication: :plain)
    account.security = 'tls'
    expect(account.smtp_settings).to include(enable_starttls: false, tls: true)
  end

  it 'records the first line of an error and clears it' do
    account = create_sending_account(user: user)
    account.record_error!(Net::SMTPAuthenticationError.new("535 Bad login\nmore #{'x' * 300}"))
    expect(account.reload.last_error).to eq('535 Bad login')
    account.verified!
    expect(account.reload).to have_attributes(last_error: nil, last_error_at: nil, verified_at: be_present)
  end

  it 'allows one account per user' do
    create_sending_account(user: user)
    expect { create_sending_account(user: user) }.to raise_error(Mongo::Error::OperationFailure, /duplicate key/)
  end

  it 'goes with its user' do
    create_sending_account(user: user)
    user.destroy
    expect(described_class.count).to eq(0)
  end

  context 'when Gmail is connected' do
    include_context 'with a Google OAuth client'

    it 'needs only an address and a refresh token' do
      account = described_class.new(user: user, kind: 'gmail_oauth', from_address: 'blog@gmail.com')
      expect(account).not_to be_valid
      expect(account.errors.attribute_names).to eq([:refresh_token])
      account.refresh_token = 'refresh-1'
      expect(account).to be_valid
      expect(account.delivery_options).to eq(account_id: account.id.to_s)
    end

    it 'is usable until Google stops accepting it, or the client goes' do
      account = create_gmail_connection(user: user)
      expect(account).to be_usable
      ENV.delete('GOOGLE_CLIENT_ID')
      expect(account).not_to be_usable
      ENV['GOOGLE_CLIENT_ID'] = 'id'
      account.disconnected!
      expect(account.reload).not_to be_usable
    end

    it 'is not usable when its token can no longer be read' do
      account = create_gmail_connection(user: user)
      account.set(refresh_token_ciphertext: 'not readable')
      expect(account.reload).to have_attributes(usable?: false, refresh_token_unreadable?: true)
    end

    it 'keeps an access token until a minute before it runs out' do
      account = create_gmail_connection(user: user, access_token_expires_at: 2.minutes.from_now)
      expect(account).to be_access_token_fresh
      travel(61.seconds) { expect(account).not_to be_access_token_fresh }
    end

    it 'stores a new access token encrypted' do
      account = create_gmail_connection(user: user)
      account.cache_access_token!(GoogleOauth::Token.new(access_token: 'access-2', expires_at: 1.hour.from_now))
      expect(account.reload.access_token).to eq('access-2')
      expect(described_class.collection.find(_id: account.id).first.to_s).not_to include('access-2')
    end
  end
end
