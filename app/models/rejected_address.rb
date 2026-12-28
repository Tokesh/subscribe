# frozen_string_literal: true

# Tells a refusal of the recipient's address, which is final, from other errors: Gmail API's own, or SMTP 5xx.
# Those can pass: Gmail answers 550 5.4.5 when the account reaches its daily limit.
module RejectedAddress
  # Enhanced status codes (RFC 3463): bad mailbox, bad domain, bad syntax, moved, no mail accepted, disabled mailbox.
  CODES = /\b5\.(?:1\.(?:1|2|3|6|10)|2\.1)\b/

  def self.match?(error)
    error.is_a?(GmailDelivery::RejectedRecipient) || error.message.match?(CODES)
  end
end
