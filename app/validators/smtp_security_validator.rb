# frozen_string_literal: true

# SMTP settings that would send the password in the clear or can never connect: a login without STARTTLS or TLS,
# implicit TLS on a port other than 465, or anything else on 465.
class SmtpSecurityValidator < ActiveModel::Validator
  TLS_PORT = 465

  def validate(account)
    if account.security == 'none' && account.username.present?
      account.errors.add(:username, 'needs STARTTLS or TLS, or the password would be sent in the clear')
    end
    check_port(account)
  end

  private

  def check_port(account)
    if account.port == TLS_PORT && account.security != 'tls'
      account.errors.add(:security, "must be TLS on port #{TLS_PORT}")
    elsif account.port != TLS_PORT && account.security == 'tls'
      account.errors.add(:security, "can be TLS only on port #{TLS_PORT}; use STARTTLS on port #{account.port}")
    end
  end
end
