# frozen_string_literal: true

# One post to one subscriber. The unique index makes fan-out safe to repeat.
class Delivery
  include Mongoid::Document
  include Mongoid::Timestamps

  field :sent_at, type: Time
  field :skipped_at, type: Time

  belongs_to :post
  belongs_to :subscriber

  index({ post_id: 1, subscriber_id: 1 }, unique: true)
  index({ subscriber_id: 1 })

  # Sends the email unless it was sent already or the reader has unsubscribed since.
  def deliver
    return if sent_at || skipped_at
    return update!(skipped_at: Time.current) unless subscriber&.confirmed?

    PostMailer.new_post(id.to_s).deliver_now
    update!(sent_at: Time.current)
  end
end
