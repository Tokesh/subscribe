# frozen_string_literal: true

module Factories
  def create_site(**attributes)
    slug = "site-#{SecureRandom.hex(4)}"
    Site.create!({ slug: slug, name: 'Test Blog', url: 'https://blog.example.test',
                   feed_url: 'https://blog.example.test/feed.xml' }.merge(attributes))
  end

  def create_subscriber(site: create_site, **attributes)
    site.subscribers.create!({ email: "reader-#{SecureRandom.hex(4)}@example.test" }.merge(attributes))
  end
end
