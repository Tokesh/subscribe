# frozen_string_literal: true

# Runs jobs on an interval. Documents are keyed by job class name.
# Claiming a run is one atomic update, so several workers never enqueue it twice.
class RecurringJob
  include Mongoid::Document

  field :next_run_at, type: Time

  def self.enqueue_due(schedules = Rails.application.config.x.recurring_jobs, now: Time.current)
    schedules.each do |name, interval|
      collection.update_one({ _id: name.to_s }, { '$setOnInsert' => { next_run_at: now } }, upsert: true)
      claimed = collection.find_one_and_update({ _id: name.to_s, next_run_at: { '$lte' => now } },
                                               { '$set' => { next_run_at: now + interval } })
      name.to_s.constantize.perform_later if claimed
    end
  end
end
