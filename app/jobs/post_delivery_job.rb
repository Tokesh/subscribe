# frozen_string_literal: true

class PostDeliveryJob < ApplicationJob
  queue_as :mailers

  def perform(delivery_id)
    Delivery.where(id: delivery_id).first&.deliver
  end
end
