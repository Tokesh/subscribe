# frozen_string_literal: true

# Deletes addresses that never confirmed. Runs daily.
class PendingCleanupJob < ApplicationJob
  queue_as :default

  def perform
    deleted = Subscriber.delete_expired_pending
    Rails.logger.info("Deleted #{deleted} unconfirmed subscribers") if deleted.positive?
  end
end
