# frozen_string_literal: true

# Deletes addresses that never confirmed or unsubscribed a while ago. Runs daily.
class SubscriberCleanupJob < ApplicationJob
  queue_as :default

  def perform
    deleted = Subscriber.delete_stale
    Rails.logger.info("Deleted #{deleted} unconfirmed or unsubscribed subscribers") if deleted.positive?
  end
end
