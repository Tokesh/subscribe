# frozen_string_literal: true

require 'rails_helper'
require 'rake'

RSpec.describe 'db:upgrade', type: :task do
  before(:all) do # rubocop:disable RSpec/BeforeAfterAll
    Rake::Task.define_task(:environment)
    load Rails.root.join('lib/tasks/upgrade.rake') unless Rake::Task.task_defined?('db:upgrade')
  end

  it 'runs the upgrade steps' do
    allow(Upgrade).to receive(:run)
    Rake::Task['db:upgrade'].invoke
    expect(Upgrade).to have_received(:run)
  end
end
