# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Mailbox do
  it 'drops a +tag' do
    expect(described_class.of('Reader+blog@Example.test')).to eq('reader@example.test')
  end

  it 'drops dots and the googlemail.com domain in Gmail addresses' do
    expect(described_class.of('r.ead.er+x@googlemail.com')).to eq('reader@gmail.com')
  end

  it 'keeps dots elsewhere' do
    expect(described_class.of('r.eader@example.test')).to eq('r.eader@example.test')
  end
end
