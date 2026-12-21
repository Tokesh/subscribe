# frozen_string_literal: true

namespace :jobs do
  # Replace Delayed Job's task rather than appending a second worker action.
  Rake::Task['jobs:work'].clear_actions if Rake::Task.task_defined?('jobs:work')

  desc 'Run the background worker, which also enqueues recurring jobs'
  task work: :environment do
    BackgroundWorker.build.start
  end

  desc 'Enqueue due recurring jobs and process at most 100 jobs, for running from cron'
  task run: :environment do
    RecurringJob.enqueue_due
    success, failure = BackgroundWorker.build.work_off
    puts "Processed #{success} jobs; #{failure} failed."
  end
end
