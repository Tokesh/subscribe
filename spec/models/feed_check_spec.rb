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

  it 'does not email known posts again when their ids change' do
    site.update!(baseline_at: 1.month.ago)
    published = 1.day.ago.change(usec: 0)
    site.posts.create!(entry_id: 'https://old.example.test/a', title: 'Post a', url: 'https://old.example.test/a.html',
                       state: 'sent', published_at: published)
    stub_feed(atom_feed(atom_entry(id: 'a', published: published.iso8601)))
    check
    expect(site.posts.find_by(entry_id: 'https://blog.example.test/a').state).to eq('skipped')
    expect(enqueued_jobs).to be_empty
  end

  it 'emails only the latest entries when many are new at once' do
    site.update!(baseline_at: 1.month.ago)
    stub_feed(atom_feed(*(1..7).map { |n| atom_entry(id: n.to_s, published: n.days.ago.iso8601) }))
    check
    expect(site.posts.where(state: 'pending').pluck(:title)).to match_array((1..5).map { |n| "Post #{n}" })
    expect(PostFanoutJob).to have_been_enqueued.exactly(5).times
  end

  it 'queues a post on a later check when queueing it failed' do
    site.update!(baseline_at: 1.day.ago)
    stub_feed(atom_feed(atom_entry(id: 'new', published: Time.current.iso8601)))
    allow(PostFanoutJob).to receive(:perform_later).and_raise(Mongo::Error::SocketError, 'down')
    check
    expect(site.feed_error).to include('SocketError')
    allow(PostFanoutJob).to receive(:perform_later).and_call_original
    travel(15.minutes) { 2.times { check } }
    expect(PostFanoutJob).to have_been_enqueued.once
  end

  it 'treats a first read that failed halfway as a first read again' do
    stub_feed(atom_feed(atom_entry(id: 'a', published: 1.hour.ago.iso8601)))
    allow(site.posts).to receive(:create!).and_raise(Mongo::Error::SocketError, 'down')
    described_class.new(site).run
    described_class.new(Site.find(site.id)).run
    expect(Post.pluck(:state)).to eq(['skipped'])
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
