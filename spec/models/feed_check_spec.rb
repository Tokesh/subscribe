# frozen_string_literal: true

require 'rails_helper'

RSpec.describe FeedCheck do
  let(:site) { create_site }

  def check
    described_class.new(site).run
    site.reload
  end

  it 'records existing entries on the first read without emailing them' do
    stub_feed(atom_feed(atom_entry(id: 'old1'), atom_entry(id: 'old2')))
    check
    expect(site.posts.pluck(:state)).to eq(%w[skipped skipped])
    expect(site).to have_attributes(baseline_at: be_present, feed_etag: '"v1"', feed_error: nil)
    expect(enqueued_jobs).to be_empty
  end

  it 'queues a new entry published after the baseline' do
    stub_feed(atom_feed(atom_entry(id: 'old')))
    check
    stub_feed(atom_feed(atom_entry(id: 'new', published: 1.minute.from_now.iso8601), atom_entry(id: 'old')))
    check
    post = site.posts.find_by(entry_id: 'https://blog.example.test/new')
    expect(post).to be_present
    expect(post.state).to eq('pending')
    expect(PostFanoutJob).to have_been_enqueued.with(post.id.to_s)
  end

  it 'skips an unknown entry dated before the baseline' do
    stub_feed(atom_feed(atom_entry(id: 'old')))
    check
    stub_feed(atom_feed(atom_entry(id: 'backdated', published: 1.year.ago.iso8601), atom_entry(id: 'old')))
    check
    expect(site.posts.find_by(entry_id: 'https://blog.example.test/backdated').state).to eq('skipped')
    expect(PostFanoutJob).not_to have_been_enqueued
  end

  it 'emails an entry dated shortly before the baseline that was not in the first read' do
    stub_feed(atom_feed(atom_entry(id: 'old', published: 1.year.ago.iso8601)))
    check
    stub_feed(atom_feed(atom_entry(id: 'draft', published: 1.day.ago.iso8601), atom_entry(id: 'old')))
    check
    expect(site.posts.find_by(entry_id: 'https://blog.example.test/draft').state).to eq('pending')
  end

  it 'does not record an entry twice' do
    stub_feed(atom_feed(atom_entry(id: 'old')))
    2.times { check }
    expect(site.posts.count).to eq(1)
  end

  it 'leaves posts alone when the feed has not changed' do
    site.update!(feed_etag: '"v1"', baseline_at: 1.day.ago)
    stub_request(:get, site.feed_url).to_return(status: 304)
    check
    expect(site.posts.count).to eq(0)
    expect(site.feed_checked_at).to be_present
  end

  it 'records a failure and keeps going' do
    stub_request(:get, site.feed_url).to_return(status: 404)
    check
    expect(site.feed_error).to eq('HTTP 404')
    expect(site.baseline_at).to be_nil
  end
end
