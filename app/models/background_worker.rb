# frozen_string_literal: true

class BackgroundWorker
  # Before each batch of jobs, enqueue recurring jobs that are due.
  class SchedulePlugin < Delayed::Plugin
    callbacks do |lifecycle|
      lifecycle.before(:loop) { |_worker| RecurringJob.enqueue_due }
    end
  end

  def self.build(options = {})
    Delayed::Worker.plugins |= [SchedulePlugin]
    Delayed::Worker.new(options)
  end
end
