# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PostDeliveryJob do
  it 'runs after confirmation emails queued later, so new subscribers do not wait for a whole list' do
    adapter = ActiveJob::QueueAdapters::DelayedJobAdapter.new
    adapter.enqueue(described_class.new('delivery'))
    adapter.enqueue(ActionMailer::MailDeliveryJob.new('SubscriptionMailer', 'confirm', 'deliver_now', args: ['id']))
    first = Delayed::Job.order_by(priority: :asc, run_at: :asc).first
    expect(first.payload_object.job_data['job_class']).to eq('ActionMailer::MailDeliveryJob')
  end
end
