# frozen_string_literal: true

require 'rails_helper'

RSpec.describe OauthState do
  let(:user) { create_user }

  it 'gives the verifier back once, for a PKCE challenge made from it' do
    issued = described_class.issue(user)
    verifier = described_class.redeem(user, issued.state)
    expect(issued.code_challenge).to eq(Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false))
    expect(described_class.redeem(user, issued.state)).to be_nil
  end

  it 'stores only a digest of the state' do
    issued = described_class.issue(user)
    expect(described_class.first.attributes.values.map(&:to_s)).not_to include(issued.state)
  end

  it "refuses another user's state, and leaves it for its user" do
    issued = described_class.issue(user)
    expect(described_class.redeem(create_user(role: 'user', email_address: 'x@example.test'), issued.state)).to be_nil
    expect(described_class.redeem(user, issued.state)).to be_present
  end

  it 'refuses an expired state and a blank one' do
    issued = described_class.issue(user)
    travel(OauthState::LIFETIME + 1.second) { expect(described_class.redeem(user, issued.state)).to be_nil }
    expect(described_class.redeem(user, '')).to be_nil
  end
end
