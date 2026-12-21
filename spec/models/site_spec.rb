# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Site do
  it 'adds the origin of its url to its origins' do
    site = create_site(url: 'https://Blog.Example.test/posts', origins: ['http://localhost:4000/'])
    expect(site.origins).to eq(['https://blog.example.test', 'http://localhost:4000'])
  end

  it 'requires a lowercase slug' do
    expect(described_class.new(slug: 'My Blog', name: 'x', url: 'https://x.test',
                               feed_url: 'https://x.test/f')).not_to be_valid
  end

  it 'requires http urls' do
    site = described_class.new(slug: 'x', name: 'x', url: 'javascript:alert(1)', feed_url: 'https://x.test/f')
    site.validate
    expect(site.errors).to include(:url)
  end

  describe '#return_url' do
    let(:site) { create_site(url: 'https://blog.example.test') }

    it 'accepts pages of the site' do
      expect(site.return_url('https://blog.example.test/2026/01/01/post.html')).to eq(
        'https://blog.example.test/2026/01/01/post.html'
      )
    end

    it 'rejects other sites' do
      expect(site.return_url('https://evil.example.test/blog.example.test')).to be_nil
    end

    it 'rejects lookalike hosts' do
      expect(site.return_url('https://blog.example.test.evil.test/')).to be_nil
    end

    it 'rejects non-http urls' do
      expect(site.return_url('javascript://blog.example.test/%0aalert(1)')).to be_nil
    end
  end

  describe '#confirmation_quota_reached?' do
    let(:site) { create_site }

    it 'counts confirmation emails sent in the last hour' do
      stub_const('ENV', ENV.to_h.merge('CONFIRMATIONS_PER_HOUR' => '2'))
      create_subscriber(site: site, confirmation_sent_at: 2.hours.ago)
      create_subscriber(site: site, confirmation_sent_at: 1.minute.ago)
      expect(site.confirmation_quota_reached?).to be(false)
      create_subscriber(site: site, confirmation_sent_at: 1.minute.ago)
      expect(site.confirmation_quota_reached?).to be(true)
    end
  end

  it 'reads origins one per line' do
    site = described_class.new(url: 'https://blog.example.test', origins_text: "https://www.example.test\n\nhttp://example.test:8080")
    site.valid?
    expect(site.origins).to eq(%w[https://blog.example.test https://www.example.test http://example.test:8080])
  end
end
