# frozen_string_literal: true

require 'csv'

# Subscribers as CSV, so the list can be moved elsewhere.
class SubscriberExport
  COLUMNS = %w[email state created_at confirmed_at unsubscribed_at].freeze

  def initialize(subscribers)
    @subscribers = subscribers
  end

  def to_csv
    CSV.generate do |csv|
      csv << COLUMNS
      @subscribers.each { |subscriber| csv << COLUMNS.map { |column| cell(subscriber[column]) } }
    end
  end

  private

  # A leading =, +, - or @ makes spreadsheets run the cell as a formula.
  def cell(value)
    value = value.utc.iso8601 if value.respond_to?(:utc)
    value = value.to_s
    value.match?(/\A[=+\-@\t\r]/) ? "'#{value}" : value
  end
end
