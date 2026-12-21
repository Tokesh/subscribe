# frozen_string_literal: true

module AdminHelper
  def admin_time(time)
    time ? time.utc.strftime('%Y-%m-%d %H:%M UTC') : '—'
  end

  # The job class from a Delayed Job handler, without loading its arguments.
  def job_name(job)
    job.handler.to_s[/job_class: (\w+)/, 1] || 'Job'
  end
end
