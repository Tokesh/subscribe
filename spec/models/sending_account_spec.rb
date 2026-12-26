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
end
