# frozen_string_literal: true

# Tells an SMTP refusal of the recipient's address, which is final, from other 5xx errors.
# Those can pass: Gmail answers 550 5.4.5 when the account reaches its daily limit.
module RejectedAddress
  # Enhanced status codes (RFC 3463): bad mailbox, bad domain, bad syntax, moved, no mail accepted, disabled mailbox.
  CODES = /\b5\.(?:1\.(?:1|2|3|6|10)|2\.1)\b/

  def self.match?(error)
    error.message.match?(CODES)
  end
end
