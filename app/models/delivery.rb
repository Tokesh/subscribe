# frozen_string_literal: true

# One post to one subscriber. The unique index makes fan-out safe to repeat.
class Delivery
  class Unavailable < StandardError; end

  include Mongoid::Document
  include Mongoid::Timestamps

  # When the delivery job was queued. Without it, the next fan-out run queues the job.
  field :queued_at, type: Time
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

    send_email
  end

  def queue
    return if queued_at

    PostDeliveryJob.perform_later(id.to_s)
    update!(queued_at: Time.current)
  end

  private

  def send_email
    PostMailer.new_post(id.to_s).deliver_now
    update!(sent_at: Time.current)
  rescue Net::SMTPFatalError => e
    raise unless RejectedAddress.match?(e)

    skip('rejected')
  end

  def skip(reason)
    update!(skipped_at: Time.current, skip_reason: reason)
  end
end
