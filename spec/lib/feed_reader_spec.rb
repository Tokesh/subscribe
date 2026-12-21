# frozen_string_literal: true

require 'rails_helper'

RSpec.describe FeedReader do
  let(:url) { 'https://blog.example.test/feed.xml' }

  it 'reads Atom entries' do
    stub_feed(atom_feed(atom_entry(id: 'one', title: 'First &amp; best')))
    entry = described_class.new(url).read.entries.first
    expect(entry).to have_attributes(id: 'https://blog.example.test/one', title: 'First & best',
                                     url: 'https://blog.example.test/one.html',
                                     published_at: Time.utc(2026, 12, 1, 10))
  end

  it 'summarizes the content as plain text' do
    content = "<p>Some <strong>bold</strong> &amp; text.</p><script>alert(1)</script>#{'<p>word</p>' * 200}"
    stub_feed(atom_feed(atom_entry(id: 'one', content: content)))
    summary = described_class.new(url).read.entries.first.summary
    expect(summary).to start_with('Some bold & text.')
    expect(summary).not_to include('<', 'alert')
    expect(summary.length).to be <= FeedReader::SUMMARY_LENGTH
  end

  it 'reads RSS items' do
    rss = <<~XML
      <?xml version="1.0"?>
      <rss version="2.0"><channel><title>T</title><link>https://x.test</link><description>d</description>
      <item><title>Hi</title><link>https://x.test/hi</link><guid>https://x.test/hi</guid>
      <pubDate>Tue, 01 Dec 2026 10:00:00 +0000</pubDate><description>&lt;p&gt;Body&lt;/p&gt;</description></item>
      </channel></rss>
    XML
    stub_feed(rss)
    expect(described_class.new(url).read.entries.first).to have_attributes(id: 'https://x.test/hi', summary: 'Body')
  end

  it 'sends conditional headers and reports an unchanged feed' do
    stub_request(:get, url).with(headers: { 'If-None-Match' => '"v1"' }).to_return(status: 304)
    result = described_class.new(url, etag: '"v1"').read
    expect(result).to be_not_modified
    expect(result.etag).to eq('"v1"')
  end

  it 'follows redirects' do
    stub_request(:get, url).to_return(status: 301, headers: { 'Location' => 'https://www.example.test/feed.xml' })
    stub_feed(atom_feed(atom_entry(id: 'one')), url: 'https://www.example.test/feed.xml')
    expect(described_class.new(url).read.entries.size).to eq(1)
  end

  it 'raises on HTTP errors' do
    stub_request(:get, url).to_return(status: 500)
    expect { described_class.new(url).read }.to raise_error(FeedReader::Error, 'HTTP 500')
  end

  it 'raises on something that is not a feed' do
    stub_feed('<html><body>nope</body></html>')
    expect { described_class.new(url).read }.to raise_error(FeedReader::Error)
  end

  it 'raises on timeouts' do
    stub_request(:get, url).to_timeout
    expect { described_class.new(url).read }.to raise_error(FeedReader::Error)
  end
end
