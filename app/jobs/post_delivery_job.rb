# frozen_string_literal: true

class PostDeliveryJob < ApplicationJob
  queue_as :mailers
  # Delayed Job runs lower numbers first. Confirmation emails keep the default, 0, so someone who subscribes
  # while a post goes out doesn't wait for the whole list, nor lose the email quota to it.
  queue_with_priority 10

  def perform(delivery_id)
    Delivery.where(id: delivery_id).first&.deliver
  end
end
