# frozen_string_literal: true

require 'net/http'
require 'rss'

# Fetches and parses an Atom or RSS feed, with conditional GET.
class FeedReader
  class Error < StandardError; end

  Entry = Data.define(:id, :title, :url, :published_at, :summary)
  Result = Data.define(:entries, :etag, :last_modified) do
    def not_modified?
      entries.nil?
    end
  end

  MAX_REDIRECTS = 3
  MAX_BYTES = 5 * 1024 * 1024
  SUMMARY_LENGTH = 400
  TIMEOUT = 10

  def initialize(url, etag: nil, last_modified: nil)
    @url = url
    @etag = etag
    @last_modified = last_modified
  end

  def read
    response = fetch(URI.parse(@url), MAX_REDIRECTS)
    return Result.new(entries: nil, etag: @etag, last_modified: @last_modified) if response.is_a?(Net::HTTPNotModified)

    Result.new(entries: parse(response.body), etag: response['etag'], last_modified: response['last-modified'])
  end

  private

  def fetch(uri, redirects)
    raise Error, "Not an http(s) URL: #{uri}" unless uri.is_a?(URI::HTTP)

    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                                                   open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(request_for(uri))
    end
    follow(uri, response, redirects)
  rescue SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse => e
    raise Error, "#{e.class}: #{e.message}"
  end

  def follow(uri, response, redirects)
    case response
    when Net::HTTPSuccess, Net::HTTPNotModified
      raise Error, 'Feed is too large' if response.body.to_s.bytesize > MAX_BYTES

      response
    when Net::HTTPRedirection
      raise Error, 'Too many redirects' if redirects.zero?

      fetch(redirect_target(uri, response), redirects - 1)
    else
      raise Error, "HTTP #{response.code}"
    end
  end

  def redirect_target(uri, response)
    location = response['location']
    raise Error, 'Redirect without a location' if location.blank?

    uri + location
  end

  def request_for(uri)
    request = Net::HTTP::Get.new(uri)
    request['User-Agent'] = 'Subscribe/1.0'
    request['If-None-Match'] = @etag if @etag
    request['If-Modified-Since'] = @last_modified if @last_modified
    request
  end

  def parse(body)
    feed = RSS::Parser.parse(body, false)
    raise Error, 'Not a feed' unless feed

    feed.items.filter_map { |item| feed.is_a?(RSS::Atom::Feed) ? atom_entry(item) : rss_entry(item) }
  rescue RSS::Error => e
    raise Error, "Invalid feed: #{e.message}"
  end

  def atom_entry(item)
    entry(id: text(item.id), title: text(item.title), url: atom_link(item),
          published_at: text(item.published || item.updated), html: text(item.content || item.summary))
  end

  def atom_link(item)
    (item.links.find { |link| [nil, 'alternate'].include?(link.rel) } || item.links.first)&.href
  end

  def text(element)
    element&.content
  end

  def rss_entry(item)
    entry(id: item.guid&.content || item.link, title: item.title, url: item.link,
          published_at: item.pubDate || item.date, html: item.description)
  end

  def entry(id:, title:, url:, published_at:, html:)
    return if id.blank? || url.blank?

    Entry.new(id: id, title: plain_text(title).presence || url, url: url, published_at: published_at&.to_time,
              summary: plain_text(html).truncate(SUMMARY_LENGTH, separator: ' '))
  end

  # Feeds may carry HTML in titles and content; emails get plain text. Block tags become spaces between words.
  def plain_text(html)
    spaced = html.to_s.gsub(%r{<(script|style)\b.*?</\1\s*>}im, '').gsub(
      %r{</(?:p|div|li|h[1-6]|blockquote|pre|tr)>|<br\s*/?>}i, '\\0 '
    )
    CGI.unescapeHTML(Rails::HTML5::FullSanitizer.new.sanitize(spaced)).squish
  end
end
