# frozen_string_literal: true

# Reads a site's feed and records new entries. New entries published after the baseline are queued for email.
class FeedCheck
  # Blog posts are often dated earlier than they go live, e.g. at midnight from the file name.
  BASELINE_GRACE = 2.days
  # More new entries than this at once look like a rebuilt feed: only the latest ones are emailed.
  MAX_POSTS_PER_READ = 5

  def initialize(site, reader: FeedReader)
    @site = site
    @reader = reader
  end

  # Records any failure on the site instead of raising, so one broken feed never stops the others.
  def run
    @site.posts.stranded.each(&:queue_fanout)
    result = read
    record(result.entries) unless result.not_modified?
    @site.update!(feed_etag: result.etag, feed_last_modified: result.last_modified,
                  feed_checked_at: Time.current, feed_error: nil)
  rescue StandardError => e
    record_failure(e)
  end

  private

  def read
    @reader.new(@site.feed_url, etag: @site.feed_etag, last_modified: @site.feed_last_modified).read
  end

  # The baseline is set last, so a first read that fails halfway is still a first read the next time.
  def record(entries)
    unknown = unknown(entries)
    to_send = @site.baseline_at ? sendable(unknown) : []
    unknown.each { |entry| add(entry, send: to_send.include?(entry)) }
    @site.update!(baseline_at: Time.current) unless @site.baseline_at
  end

  def unknown(entries)
    known = @site.posts.where(:entry_id.in => entries.map(&:id)).pluck(:entry_id).to_set
    entries.uniq(&:id).reject { |entry| known.include?(entry.id) }
  end

  def sendable(entries)
    entries.select { |entry| after_baseline?(entry) && !renamed?(entry) }.max_by(MAX_POSTS_PER_READ, &:published_at)
  end

  def after_baseline?(entry)
    entry.published_at.present? && entry.published_at >= @site.baseline_at - BASELINE_GRACE
  end

  # Entry IDs are often URLs, so a new domain or permalink gives known posts new IDs.
  def renamed?(entry)
    @site.posts.exists?(title: entry.title, published_at: entry.published_at)
  end

  def add(entry, send:)
    post = @site.posts.create!(entry_id: entry.id, title: entry.title, url: entry.url, summary: entry.summary,
                               published_at: entry.published_at, state: send ? 'pending' : 'skipped')
    post.queue_fanout if send
  rescue Mongo::Error::OperationFailure => e
    raise unless e.code == 11_000 # Another check recorded it first.
  end

  # Without validations, so the failure is recorded whatever state the site is in. Raises when MongoDB is down.
  def record_failure(error)
    message = error.is_a?(FeedReader::Error) ? error.message : "#{error.class}: #{error.message}"
    message = message.dup.force_encoding(Encoding::UTF_8).scrub.truncate(500)
    @site.set(feed_checked_at: Time.current, feed_error: message)
    Rails.logger.warn("Feed check failed for site #{@site.slug}: #{message}")
  end
end
