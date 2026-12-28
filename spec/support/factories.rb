# frozen_string_literal: true

module Factories
  # Sites belong to the owner unless told otherwise.
  def create_site(user: User.owner || create_user, **attributes)
    slug = "site-#{SecureRandom.hex(4)}"
    Site.create!({ user: user, slug: slug, name: 'Test Blog', url: 'https://blog.example.test',
                   feed_url: 'https://blog.example.test/feed.xml' }.merge(attributes))
  end

  def create_subscriber(site: create_site, **attributes)
    site.subscribers.create!({ email: "reader-#{SecureRandom.hex(4)}@example.test" }.merge(attributes))
  end
end
