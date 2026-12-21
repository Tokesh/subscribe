# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BackgroundWorker do
  it 'schedules recurring jobs and works them off in a thread, then stops' do
    allow(RecurringJob).to receive(:enqueue_due)
    worker = instance_double(Delayed::Worker, work_off: [0, 0])
    allow(described_class).to receive(:build).and_return(worker)
    described_class.start(poll: 0.01)
    sleep 0.1
    described_class.stop
    expect(RecurringJob).to have_received(:enqueue_due).at_least(:once)
    expect(worker).to have_received(:work_off).at_least(:once)
  end

  it 'keeps running when a batch fails' do
    allow(RecurringJob).to receive(:enqueue_due).and_raise(Mongo::Error::NoServerAvailable.allocate)
    allow(Rails.logger).to receive(:error)
    expect { described_class.work_once }.not_to raise_error
    expect(Rails.logger).to have_received(:error)
  end
end
