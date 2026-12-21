# frozen_string_literal: true

# Reads a site's feed and records new entries. New entries published after the baseline are queued for email.
class FeedCheck
  # Blog posts are often dated earlier than they go live, e.g. at midnight from the file name.
  BASELINE_GRACE = 2.days

  def initialize(site, reader: FeedReader)
    @site = site
    @reader = reader
  end

  def run
    result = read
    record(result.entries) unless result.not_modified?
    @site.update!(feed_etag: result.etag, feed_last_modified: result.last_modified,
                  feed_checked_at: Time.current, feed_error: nil)
  rescue FeedReader::Error => e
    @site.update!(feed_checked_at: Time.current, feed_error: e.message)
    Rails.logger.warn("Feed check failed for site #{@site.slug}: #{e.message}")
  end

  private

  def read
    @reader.new(@site.feed_url, etag: @site.feed_etag, last_modified: @site.feed_last_modified).read
  end

  def record(entries)
    first_read = @site.baseline_at.nil?
    @site.update!(baseline_at: Time.current) if first_read
    unknown(entries).each { |entry| add(entry, send: !first_read && after_baseline?(entry)) }
  end

  def unknown(entries)
    known = @site.posts.where(:entry_id.in => entries.map(&:id)).pluck(:entry_id).to_set
    entries.reject { |entry| known.include?(entry.id) }
  end

  def after_baseline?(entry)
    entry.published_at.present? && entry.published_at >= @site.baseline_at - BASELINE_GRACE
  end

  def add(entry, send:)
    post = @site.posts.create!(entry_id: entry.id, title: entry.title, url: entry.url, summary: entry.summary,
                               published_at: entry.published_at, state: send ? 'pending' : 'skipped')
    PostFanoutJob.perform_later(post.id.to_s) if send
  rescue Mongo::Error::OperationFailure => e
    raise unless e.code == 11_000 # Another check recorded it first.
  end
end
