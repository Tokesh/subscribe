# frozen_string_literal: true

# Spellings of an address that deliver to the same inbox share a mailbox: a +tag is dropped everywhere, since many
# providers ignore it, and Gmail also ignores dots and the googlemail.com domain. Grouping too much only means fewer
# emails.
module Mailbox
  GMAIL = %w[gmail.com googlemail.com].freeze

  def self.of(email)
    local, domain = Subscriber.normalize_email(email).split('@', 2)
    return local if domain.nil?

    local = local.split('+', 2).first.to_s
    if GMAIL.include?(domain)
      local = local.delete('.')
      domain = 'gmail.com'
    end
    "#{local}@#{domain}"
  end
end
