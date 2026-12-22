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
  config.action_mailer.perform_deliveries = ENV['SMTP_ADDRESS'].present? && ENV['MAIL_FROM'].present?
  unless config.action_mailer.perform_deliveries
    config.after_initialize { Rails.logger.warn('SMTP_ADDRESS and MAIL_FROM are not set: no email will be sent.') }
  end
  config.action_mailer.raise_delivery_errors = true
  config.action_mailer.delivery_method = :smtp
  config.action_mailer.smtp_settings = {
    address: ENV.fetch('SMTP_ADDRESS', nil), port: ENV.fetch('SMTP_PORT', 587).to_i,
    domain: app_hosts.first,
    user_name: ENV.fetch('SMTP_USERNAME', nil), password: ENV.fetch('SMTP_PASSWORD', nil),
    authentication: ENV['SMTP_USERNAME'].present? ? :plain : nil, enable_starttls_auto: true,
    open_timeout: 5, read_timeout: 5
  }
  config.action_mailer.default_url_options = { host: app_hosts.first, protocol: 'https' }
  config.action_dispatch.log_rescued_responses = false
  config.hosts = app_hosts
  config.host_authorization = { exclude: ->(request) { request.path == '/up' } }
end
