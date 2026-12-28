# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Warning about retired variables' do # rubocop:disable RSpec/DescribeClass
  let(:initializer) { Rails.root.join('config/initializers/retired_env_warning.rb') }
  let(:retired) { %w[ADMIN_PASSWORD ADMIN_USERNAME SMTP_ADDRESS SMTP_PORT SMTP_USERNAME SMTP_PASSWORD MAIL_FROM] }

  # One example, loading the file last with variables set: Ruby's coverage keeps only the last load.
  it 'warns only while a retired variable is still set, naming each one' do
    allow(Rails.logger).to receive(:warn)
    stub_const('ENV', ENV.to_h.except(*retired))
    load initializer
    expect(Rails.logger).not_to have_received(:warn)
    stub_const('ENV', ENV.to_h.except(*retired).merge('ADMIN_PASSWORD' => 'x', 'SMTP_ADDRESS' => 'smtp.example.test'))
    load initializer
    expect(Rails.logger).to have_received(:warn)
      .with(%r{ADMIN_PASSWORD, SMTP_ADDRESS are no longer used.*/admin\b.*/admin/sending})
  end
end
