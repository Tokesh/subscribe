# frozen_string_literal: true

Delayed::Worker.destroy_failed_jobs = false
Delayed::Worker.max_run_time = 5.minutes
Delayed::Worker.queues = ENV.fetch('JOB_QUEUES', '').split(',').map(&:strip).reject(&:empty?)
