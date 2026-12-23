# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Unsubscribes' do
  let(:subscriber) { create_subscriber(state: 'confirmed') }

  it 'asks before unsubscribing' do
    get unsubscribe_path(token: subscriber.unsubscribe_token)
    expect(response).to have_http_status(:ok)
    expect(subscriber.reload).to be_confirmed
  end

  it 'unsubscribes on POST, as one-click unsubscribe does' do
    post unsubscribe_path(token: subscriber.unsubscribe_token), params: { 'List-Unsubscribe' => 'One-Click' }
    expect(response.body).to include("You're unsubscribed")
    expect(subscriber.reload).to have_attributes(state: 'unsubscribed', unsubscribed_at: be_present)
  end

  it 'says the address is unsubscribed once it has been deleted' do
    token = subscriber.unsubscribe_token
    subscriber.destroy
    post unsubscribe_path(token: token), params: { 'List-Unsubscribe' => 'One-Click' }
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("You're unsubscribed", 'no longer on the list')
  end

  it 'answers 404 for a bad token' do
    post unsubscribe_path(token: 'nope')
    expect(response).to have_http_status(:not_found)
  end
end
