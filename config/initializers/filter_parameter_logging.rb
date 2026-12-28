# frozen_string_literal: true

# Email addresses, tokens, passwords, the setup secret and admin searches never appear in logs.
Rails.application.config.filter_parameters += [:email, :token, :website, :passw, :secret, /\Aq\z/]
