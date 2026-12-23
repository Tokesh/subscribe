# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Confirmations' do
  let(:subscriber) { create_subscriber }

  it 'shows a button without confirming, so link scanners do nothing' do
    get confirmation_path(token: subscriber.confirmation_token)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(subscriber.email)
    expect(subscriber.reload).to be_pending
  end

  it 'confirms on POST' do
    post confirmation_path(token: subscriber.confirmation_token)
    expect(response.body).to include("You're subscribed")
    expect(subscriber.reload).to have_attributes(state: 'confirmed', confirmed_at: be_present)
  end

  it 'keeps tokens out of the request log' do
    token = subscriber.confirmation_token
    env = Rack::MockRequest.env_for(confirmation_path(token: token))
    request = ActionDispatch::Request.new(Rails.application.env_config.merge(env))
    expect(request.filtered_path).to eq('/confirm?token=[FILTERED]')
  end

  it 'answers 404 without a token' do
    get confirmation_path
    expect(response).to have_http_status(:not_found)
  end

  it 'does not resubscribe with a link from before unsubscribing' do
    token = subscriber.confirmation_token
    subscriber.update!(state: 'unsubscribed', unsubscribed_at: Time.current)
    post confirmation_path(token: token)
    expect(response).to have_http_status(:not_found)
    expect(response.body).to include('expired')
    expect(subscriber.reload).to be_unsubscribed
  end

  it 'explains an expired link' do
    token = subscriber.confirmation_token
    travel 4.days do
      post confirmation_path(token: token)
    end
    expect(response).to have_http_status(:not_found)
    expect(response.body).to include('expired', 'work for 3 days')
    expect(subscriber.reload).to be_pending
  end
end
