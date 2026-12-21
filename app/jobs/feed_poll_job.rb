# frozen_string_literal: true

class FeedPollJob < ApplicationJob
  queue_as :default

  def perform
    Site.each { |site| FeedCheck.new(site).run }
  end
end
