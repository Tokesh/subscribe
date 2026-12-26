# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Warning about the old admin variables' do # rubocop:disable RSpec/DescribeClass
  let(:initializer) { Rails.root.join('config/initializers/admin_env_warning.rb') }

  # One example, loading the file last with the variable set: Ruby's coverage keeps only the last load.
  it 'warns only while ADMIN_PASSWORD is still set' do
    allow(Rails.logger).to receive(:warn)
    stub_const('ENV', ENV.to_h.except('ADMIN_PASSWORD', 'ADMIN_USERNAME'))
    load initializer
    expect(Rails.logger).not_to have_received(:warn)
    stub_const('ENV', ENV.to_h.merge('ADMIN_PASSWORD' => 'secret'))
    load initializer
    expect(Rails.logger).to have_received(:warn).with(/no longer used/)
  end
end
