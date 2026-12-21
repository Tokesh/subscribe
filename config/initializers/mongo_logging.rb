# frozen_string_literal: true

# Driver debug logs include query filters, and those contain email addresses: keep queries out of the logs.
Rails.application.config.after_initialize do
  logger = ActiveSupport::Logger.new(Rails.env.production? ? $stdout : Rails.root.join("log/#{Rails.env}.log"))
  logger.level = Logger::INFO
  Mongo::Logger.logger = logger
  Mongoid.logger = logger
end
