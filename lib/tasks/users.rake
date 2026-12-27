# frozen_string_literal: true

namespace :users do
  desc 'Give a user (the owner by default) a new random password, sign them out everywhere and lift sign-in limits'
  task :reset_password, [:email_address] => :environment do |_task, args|
    user = if args[:email_address]
             User.where(email_address: User.normalize_email(args[:email_address])).first
           else
             User.owner
           end
    abort 'No such user. Without an account, open /admin to set one up.' unless user

    password = SecureRandom.base58(24)
    user.update!(password: password, password_confirmation: password)
    user.sessions.delete_all
    FailedAttempt.clear_sign_in!(user.email_address)
    puts "New password for #{user.email_address}: #{password}"
  end
end
