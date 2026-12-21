# frozen_string_literal: true

# Email addresses, tokens and admin searches never appear in logs.
Rails.application.config.filter_parameters += [:email, :token, :website, /\Aq\z/]
