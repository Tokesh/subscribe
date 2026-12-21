# frozen_string_literal: true

require 'rails_helper'

RSpec.describe RecurringJob do
  let(:schedules) { { FeedPollJob: 15.minutes } }

  it 'enqueues a job on the first run, then waits for the interval' do
    now = Time.current
    described_class.enqueue_due(schedules, now: now)
    described_class.enqueue_due(schedules, now: now + 1.minute)
    expect(FeedPollJob).to have_been_enqueued.once
    described_class.enqueue_due(schedules, now: now + 16.minutes)
    expect(FeedPollJob).to have_been_enqueued.twice
  end
end
