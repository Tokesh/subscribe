# frozen_string_literal: true

namespace :db do
  desc 'Bring data from earlier versions up to date; safe to run any number of times'
  task upgrade: :environment do
    Upgrade.run
  end
end
