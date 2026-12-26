# frozen_string_literal: true

require 'rails_helper'

RSpec.describe EncryptedField do
  let(:account) { create_sending_account(user: create_user, password: 'app password') }

  it 'stores only ciphertext and reads the value back' do
    document = SendingAccount.collection.find(_id: account.id).first
    expect(document.keys).not_to include('password')
    expect(document['password_ciphertext']).to be_present
    expect(document.to_s).not_to include('app password')
    expect(SendingAccount.find(account.id).password).to eq('app password')
  end

  it 'reads nothing, rather than failing, when the key changed' do
    other_key = ActiveSupport::MessageEncryptor.new(SecureRandom.bytes(32), cipher: 'aes-256-gcm')
    account.set(password_ciphertext: other_key.encrypt_and_sign('app password'))
    account.reload
    expect(account.password).to be_nil
    expect(account).to be_password_unreadable
    expect(account).not_to be_usable
  end

  it 'clears the value' do
    account.update!(username: nil, password: nil)
    expect(account.reload).to have_attributes(password: nil, password_ciphertext: nil, password_unreadable?: false)
  end
end
