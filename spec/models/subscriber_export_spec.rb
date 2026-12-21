# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SubscriberExport do
  it 'neutralizes values that spreadsheets would run as formulas' do
    subscriber = create_subscriber(email: '=cmd@example.test')
    expect(described_class.new([subscriber]).to_csv.lines.last).to start_with("'=cmd@example.test,pending,")
  end
end
