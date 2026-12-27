# frozen_string_literal: true

require 'rails_helper'
require 'rake'

RSpec.describe 'users:reset_password', type: :task do
  before(:all) do # rubocop:disable RSpec/BeforeAfterAll
    Rake::Task.define_task(:environment)
    load Rails.root.join('lib/tasks/users.rake') unless Rake::Task.task_defined?('users:reset_password')
  end

  let(:task) { Rake::Task['users:reset_password'] }

  after { task.reenable }

  it "gives the owner a new password and ends the owner's sessions" do
    owner = create_user(email_address: 'owner@example.test')
    owner.sessions.create!
    expect { task.invoke }.to output(/New password for owner@example.test: (\S{24})$/).to_stdout
    expect(owner.reload.authenticate(Auth::PASSWORD)).to be(false)
    expect(owner.sessions.count).to eq(0)
  end

  it 'lifts the sign-in limits on the address' do
    owner = create_user(email_address: 'owner@example.test')
    FailedAttempt.record!(FailedAttempt.sign_in_key(owner.email_address))
    FailedAttempt.record!(FailedAttempt.sign_in_key(owner.email_address, '192.0.2.1'))
    FailedAttempt.record!(FailedAttempt.sign_in_key('other@example.test'))
    expect { task.invoke }.to output.to_stdout
    expect(FailedAttempt.pluck(:key)).to eq([FailedAttempt.sign_in_key('other@example.test')])
  end

  it 'resets the user with the given address' do
    create_user(role: 'owner')
    user = create_user(email_address: 'user@example.test', role: 'user')
    expect { task.invoke('USER@example.test') }.to output(/user@example.test/).to_stdout
    expect(user.reload.authenticate(Auth::PASSWORD)).to be(false)
  end

  it 'stops when there is no such user' do
    expect { task.invoke }.to raise_error(SystemExit).and output(/No such user/).to_stderr
  end
end
