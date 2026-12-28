# frozen_string_literal: true

module Factories
  # Sites belong to the owner unless told otherwise, and their owner can send.
  def create_site(user: User.owner || create_user, **attributes)
    create_sending_account(user: user) unless user.sending_account
    slug = "site-#{SecureRandom.hex(4)}"
    Site.create!({ user: user, slug: slug, name: 'Test Blog', url: 'https://blog.example.test',
                   feed_url: 'https://blog.example.test/feed.xml' }.merge(attributes))
  end

  def create_sending_account(user:, **attributes)
    SendingAccount.create!({ user: user, kind: 'smtp', host: 'smtp.example.test', port: 587, security: 'starttls',
                             username: 'sender@example.test', password: 'smtp password',
                             from_address: 'sender@example.test' }.merge(attributes))
  end

  def create_subscriber(site: create_site, **attributes)
    site.subscribers.create!({ email: "reader-#{SecureRandom.hex(4)}@example.test" }.merge(attributes))
  end
end
