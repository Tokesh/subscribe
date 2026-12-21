# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SubscriptionMailer do
  it 'sends from the site name' do
    subscriber = create_subscriber
    mail = described_class.confirm(subscriber.id.to_s)
    expect(mail[:from].display_names).to eq(['Test Blog'])
  end

  it 'sends nothing once the subscriber is confirmed' do
    subscriber = create_subscriber(state: 'confirmed')
    expect(described_class.confirm(subscriber.id.to_s).message).to be_a(ActionMailer::Base::NullMail)
  end
end
