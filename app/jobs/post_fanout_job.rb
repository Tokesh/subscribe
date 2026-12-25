# frozen_string_literal: true

# Creates and queues one delivery per confirmed subscriber.
# Safe to run again: it queues only the deliveries that an earlier run didn't.
class PostFanoutJob < ApplicationJob
  queue_as :default

  def perform(post_id)
    post = Post.where(id: post_id, :state.in => %w[pending sending]).first
    return unless post

    post.update!(state: 'sending')
    post.site.subscribers.confirmed.only(:_id).each_slice(500) { |batch| queue_deliveries(post, batch) }
    post.update!(state: 'sent', sent_at: Time.current, recipients_count: post.deliveries.count)
  end

  private

  def queue_deliveries(post, subscribers)
    existing = post.deliveries.where(:subscriber_id.in => subscribers.map(&:id)).index_by(&:subscriber_id)
    subscribers.each do |subscriber|
      (existing[subscriber.id] || Delivery.create!(post: post, subscriber_id: subscriber.id)).queue
    rescue Mongo::Error::OperationFailure => e
      raise unless e.code == 11_000 # Another run created it, and queues it.
    end
  end
end
