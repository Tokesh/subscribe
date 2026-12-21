# frozen_string_literal: true

module Feeds
  def atom_entry(id:, title: "Post #{id}", published: '2026-12-01T10:00:00+00:00', content: '<p>Hello</p>')
    <<~XML
      <entry>
        <title type="html"><![CDATA[#{title}]]></title>
        <link rel="alternate" type="text/html" href="https://blog.example.test/#{id}.html" />
        <id>https://blog.example.test/#{id}</id>
        <published>#{published}</published>
        <updated>#{published}</updated>
        <content type="html">#{CGI.escapeHTML(content)}</content>
      </entry>
    XML
  end

  def atom_feed(*entries)
    <<~XML
      <?xml version="1.0" encoding="utf-8"?>
      <feed xmlns="http://www.w3.org/2005/Atom" xml:lang="en">
        <title type="text">Test Blog</title>
        <link rel="self" type="application/atom+xml" href="https://blog.example.test/feed.xml" />
        <updated>2026-12-01T10:00:00+00:00</updated>
        <id>https://blog.example.test/</id>
        #{entries.join}
      </feed>
    XML
  end

  def stub_feed(body, url: 'https://blog.example.test/feed.xml', etag: '"v1"')
    stub_request(:get, url).to_return(status: 200, body: body, headers: { 'ETag' => etag })
  end
end
