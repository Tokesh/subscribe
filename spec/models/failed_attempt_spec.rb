# frozen_string_literal: true

require 'rails_helper'

RSpec.describe FailedAttempt do
  it 'counts attempts per key within the window' do
    2.times { described_class.record!('a') }
    described_class.record!('b')
    expect(described_class.exceeded?('a', 2)).to be(true)
    expect(described_class.exceeded?('b', 2)).to be(false)
  end

  it 'ignores attempts older than the window that MongoDB has not deleted yet' do
    described_class.create!(key: 'a', created_at: 2.hours.ago)
    expect(described_class.exceeded?('a', 1)).to be(false)
  end
end
