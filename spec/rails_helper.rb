# frozen_string_literal: true

ENV['RAILS_ENV'] = 'test'
require_relative 'spec_helper'
require_relative '../config/environment'
require 'rspec/rails'
require 'webmock/rspec'
require_relative 'support/auth'
require_relative 'support/factories'
require_relative 'support/feeds'
require_relative 'support/google'

RSpec.configure do |config|
  config.include Auth
  config.include Factories
  config.include Feeds
  config.include Google
  config.include ActiveJob::TestHelper
  config.include ActiveSupport::Testing::TimeHelpers
  config.infer_spec_type_from_file_location!

  config.before(:suite) do
    database = Mongoid.default_client.database.name
    raise "Refusing to test against database #{database.inspect}" unless database.match?(/\Asubscribe_test(?:_|\z)/)

    Mongoid.purge!
    Rails.application.eager_load!
    Mongoid.models.each(&:create_indexes)
  end

  config.before do
    ActionMailer::Base.deliveries.clear
    clear_enqueued_jobs
  end

  config.after { Mongoid.models.each(&:delete_all) }
end
