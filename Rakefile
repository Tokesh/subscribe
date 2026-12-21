# frozen_string_literal: true

require_relative 'config/application'

Rails.application.load_tasks

desc 'Lint Ruby'
# rubocop:disable-next Rails/RakeEnvironment -- Tooling tasks must not initialize Rails or connect to MongoDB.
task :lint do
  sh 'bundle exec rubocop'
end

task default: %i[spec lint]
