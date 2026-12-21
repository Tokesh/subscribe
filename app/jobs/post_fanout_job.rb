# frozen_string_literal: true

# Creates one delivery per confirmed subscriber. Safe to run again: existing deliveries are left alone.
class PostFanoutJob < ApplicationJob
  queue_as :default

  def perform(post_id)
    post = Post.where(id: post_id, :state.in => %w[pending sending]).first
    return unless post

    post.update!(state: 'sending')
    post.site.subscribers.confirmed.only(:_id).each_slice(500) { |batch| queue_deliveries(post, batch) }
    post.update!(state: 'sent', sent_at: Time.current)
  end

  private

  def queue_deliveries(post, subscribers)
    subscribers.each do |subscriber|
      delivery = Delivery.create!(post: post, subscriber_id: subscriber.id)
      PostDeliveryJob.perform_later(delivery.id.to_s)
    rescue Mongo::Error::OperationFailure => e
      raise unless e.code == 11_000 # Queued by an earlier run.
    end
  end
end
