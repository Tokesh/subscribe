# frozen_string_literal: true

Rails.application.configure do
  # APP_HOST may list several hostnames, separated by commas; links in emails use the first.
  # Required: without it, links in emails would point at localhost and the real hostname would be refused.
  app_hosts = ENV.fetch('APP_HOST', '').split(',').map(&:strip).reject(&:empty?)
  raise 'APP_HOST is required in production' if app_hosts.empty?

  config.enable_reloading = false
  config.eager_load = true
  config.consider_all_requests_local = false
  config.action_controller.perform_caching = true
  # A single small instance; rate limits are kept in memory.
  config.cache_store = :memory_store
  config.assume_ssl = true
  config.force_ssl = true
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == '/up' } } }
  config.log_tags = [:request_id]
  config.logger = ActiveSupport::TaggedLogging.logger($stdout)
  config.log_level = ENV.fetch('RAILS_LOG_LEVEL', 'info')
  config.silence_healthcheck_path = '/up'
  config.active_support.report_deprecations = false
  config.action_mailer.raise_delivery_errors = true
  config.action_mailer.delivery_method = :smtp
  # Each email adds its sending account's server, login and TLS settings to these (see ApplicationMailer).
  config.action_mailer.smtp_settings = { domain: app_hosts.first, open_timeout: 5, read_timeout: 5 }
  config.action_mailer.default_url_options = { host: app_hosts.first, protocol: 'https' }
  config.action_dispatch.log_rescued_responses = false
  config.hosts = app_hosts
  config.host_authorization = { exclude: ->(request) { request.path == '/up' } }
end
