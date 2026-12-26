# frozen_string_literal: true

module AdminHelper
  SENDING_PROVIDERS = { 'gmail' => 'Gmail, app password', 'smtp' => 'SMTP', 'gmail_oauth' => 'Gmail, connected' }.freeze

  def sending_provider(account)
    SENDING_PROVIDERS.fetch(account.kind)
  end

  def admin_time(time)
    time ? time.utc.strftime('%Y-%m-%d %H:%M UTC') : '—'
  end

  # How many emails a post went out in. Until the fan-out has finished, the number of recipients isn't known.
  def post_emails(post)
    return '—' if post.state == 'skipped'

    post.recipients_count ? "#{post.sent_count} of #{post.recipients_count}" : "#{post.sent_count} sent"
  end

  # The job class from a Delayed Job handler, without loading its arguments.
  def job_name(job)
    job.handler.to_s[/job_class: (\w+)/, 1] || 'Job'
  end
end
