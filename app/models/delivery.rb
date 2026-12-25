# frozen_string_literal: true

# One post to one subscriber. The unique index makes fan-out safe to repeat.
class Delivery
  class Unavailable < StandardError; end
  # Another job is sending this delivery. Raised so the job retries and then finds it sent.
  class InProgress < StandardError; end

  # How long a job holds a delivery while it sends it. Longer than a job may run, so a job that died stops holding it.
  SEND_LEASE = 10.minutes

  include Mongoid::Document
  include Mongoid::Timestamps

  # When the delivery job was queued. Without it, the next fan-out run queues the job.
  field :queued_at, type: Time
  # When a job claimed the delivery to send it, so that two jobs for it never both send.
  field :sending_at, type: Time
  field :sent_at, type: Time
  field :skipped_at, type: Time
  field :skip_reason, type: String

  belongs_to :post
  belongs_to :subscriber

  index({ post_id: 1, subscriber_id: 1 }, unique: true)
  index({ subscriber_id: 1 })

  # Sends the email unless it was sent already or the reader has unsubscribed since.
  def deliver
    return if sent_at || skipped_at
    return skip('unsubscribed') unless subscriber&.confirmed?
    # Without SMTP settings Rails drops email silently; fail instead, so the job retries once email is set up.
    raise Unavailable, 'Email delivery is not configured' unless ActionMailer::Base.perform_deliveries

    send_claimed if claimed?
  end

  def queue
    return if queued_at

    PostDeliveryJob.perform_later(id.to_s)
    update!(queued_at: Time.current)
  end

  private

  # False when another job has just sent it; raises while another job is sending it, so this job retries.
  def claimed?
    return true if claim
    return false if reload.sent_at || skipped_at

    raise InProgress, "Delivery #{id} is being sent by another job"
  end

  def send_claimed
    send_email
  rescue StandardError
    unset(:sending_at) # Sending failed: let the retry claim it right away.
    raise
  end

  # One atomic update, so of two jobs for the same delivery, running at once, only one sends.
  # Jobs are queued at least once: a crash between queueing a job and recording it queues it again.
  def claim
    now = Time.current
    Delivery.where(id: id, sent_at: nil, skipped_at: nil)
            .any_of({ sending_at: nil }, { :sending_at.lt => now - SEND_LEASE })
            .find_one_and_update({ '$set' => { sending_at: now } })
  end

  def send_email
    PostMailer.new_post(id.to_s).deliver_now
    update!(sent_at: Time.current)
    post.inc(sent_count: 1)
  rescue Net::SMTPFatalError => e
    raise unless RejectedAddress.match?(e)

    skip('rejected')
  end

  def skip(reason)
    update!(skipped_at: Time.current, skip_reason: reason)
  end
end
