# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Filtered parameters' do # rubocop:disable RSpec/DescribeClass
  subject(:filtered) do
    ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter(params)
  end

  let(:params) do
    { 'code' => 'c', 'state' => 's', 'q' => 'x', 'password' => 'p', 'code_challenge' => 'cc',
      'subscriber_state' => 'ss' }
  end

  it "hides Google's code and state, searches and passwords" do
    expect(filtered.values_at('code', 'state', 'q', 'password')).to all(eq('[FILTERED]'))
  end

  it 'keeps keys that only contain code or state' do
    expect(filtered.slice('code_challenge',
                          'subscriber_state')).to eq('code_challenge' => 'cc', 'subscriber_state' => 'ss')
  end
end
