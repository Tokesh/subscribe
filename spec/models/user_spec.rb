# frozen_string_literal: true

require 'rails_helper'

RSpec.describe User do
  it 'normalizes the email address' do
    expect(create_user(email_address: ' Me@Example.TEST ').email_address).to eq('me@example.test')
  end

  it 'needs a long enough password and a real address' do
    user = described_class.new(email_address: 'not an address', password: 'short', role: 'owner')
    expect(user).not_to be_valid
    expect(user.errors.attribute_names).to include(:email_address, :password)
  end

  it 'allows only one owner' do
    create_user(role: 'owner')
    expect { create_user(role: 'owner') }.to raise_error(Mongo::Error::OperationFailure, /duplicate key/)
    expect { create_user(role: 'user') }.not_to raise_error
  end

  it 'tells whether setup is needed and who the owner is' do
    expect(described_class.setup_needed?).to be(true)
    owner = create_user(role: 'owner')
    expect(described_class.setup_needed?).to be(false)
    expect(described_class.owner).to eq(owner)
  end

  it 'finds a user by address and password' do
    user = create_user(email_address: 'me@example.test')
    expect(described_class.authenticate_by(email_address: 'ME@example.test', password: Auth::PASSWORD)).to eq(user)
    expect(described_class.authenticate_by(email_address: 'me@example.test', password: 'wrong')).to be_nil
    expect(described_class.authenticate_by(email_address: 'other@example.test', password: Auth::PASSWORD)).to be_nil
  end

  it 'makes the owner an admin' do
    expect(create_user(role: 'owner')).to be_admin
    expect(create_user(role: 'user')).not_to be_admin
  end

  it "can't be deleted while it owns sites" do
    user = create_user
    create_site(user: user)
    expect(user.destroy).to be(false)
    expect(user.errors[:sites]).not_to be_empty
  end

  it 'deletes its sessions with it' do
    user = create_user
    user.sessions.create!
    user.destroy
    expect(Session.count).to eq(0)
  end
end
