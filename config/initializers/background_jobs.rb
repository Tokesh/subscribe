# frozen_string_literal: true

Delayed::Worker.destroy_failed_jobs = false
Delayed::Worker.max_run_time = 5.minutes
Delayed::Worker.queues = ENV.fetch('JOB_QUEUES', '').split(',').map(&:strip).reject(&:empty?)

Rails.application.config.x.recurring_jobs = {
  FeedPollJob: ENV.fetch('FEED_POLL_MINUTES', 15).to_i.minutes,
  SubscriberCleanupJob: 1.day
}
