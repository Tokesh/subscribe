# frozen_string_literal: true

class BackgroundWorker
  # Before each batch of jobs, enqueue recurring jobs that are due.
  class SchedulePlugin < Delayed::Plugin
    callbacks do |lifecycle|
      lifecycle.before(:loop) { |_worker| RecurringJob.enqueue_due }
    end
  end

  POLL_SECONDS = 5

  def self.build(options = {})
    Delayed::Worker.plugins |= [SchedulePlugin]
    Delayed::Worker.new(options)
  end

  # Runs jobs in a thread of the web process, so a single small container can do everything.
  # Unlike Delayed::Worker#start, it installs no signal handlers, leaving shutdown to the web server.
  def self.start(poll: POLL_SECONDS)
    @stopping = false
    @thread = Thread.new do
      Thread.current.name = 'background-worker'
      until @stopping
        work_once
        sleep poll unless @stopping
      end
    end
  end

  # Lets the job in progress finish, up to a timeout.
  def self.stop(timeout: 25)
    @stopping = true
    @thread&.wakeup
    @thread&.join(timeout)
  rescue ThreadError
    nil
  end

  def self.work_once
    Rails.application.executor.wrap do
      RecurringJob.enqueue_due
      build.work_off
    end
  rescue StandardError => e
    Rails.logger.error("Background worker: #{e.class}: #{e.message}")
  end
end
