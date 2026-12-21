# frozen_string_literal: true

require 'rails_helper'

RSpec.describe FeedPollJob do
  let(:broken) { create_site(feed_url: 'https://broken.example.test/feed.xml') }
  let(:working) { create_site(feed_url: 'https://working.example.test/feed.xml') }

  before { stub_feed(atom_feed(atom_entry(id: 'a')), url: working.feed_url) }

  {
    'a dropped connection' => ->(stub) { stub.to_raise(EOFError) },
    'corrupt compression' => ->(stub) { stub.to_raise(Zlib::DataError) },
    'an invalid redirect' => ->(stub) { stub.to_return(status: 302, headers: { 'Location' => 'https://not valid/' }) },
    'a redirect without a location' => ->(stub) { stub.to_return(status: 302) },
    'an invalid encoding' => ->(stub) { stub.to_return(body: "\xff\xfe<rss".b) }
  }.each do |problem, respond|
    it "records #{problem} and reads the other feeds" do
      respond.call(stub_request(:get, broken.feed_url))
      described_class.perform_now
      expect(broken.reload).to have_attributes(feed_error: be_present, feed_checked_at: be_present)
      expect(working.reload).to have_attributes(feed_error: nil, baseline_at: be_present)
    end
  end
end
