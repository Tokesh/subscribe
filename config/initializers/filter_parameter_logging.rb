# frozen_string_literal: true

# Email addresses, tokens, passwords, the setup secret, Google's OAuth code and state, and admin searches never
# appear in logs.
Rails.application.config.filter_parameters += [:email, :token, :website, :passw, :secret, :code, :state, /\Aq\z/]
