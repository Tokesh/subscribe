# frozen_string_literal: true

# The admin account now lives in the database; old installs may still set these.
if ENV['ADMIN_PASSWORD'].present? || ENV['ADMIN_USERNAME'].present?
  Rails.logger.warn('ADMIN_PASSWORD and ADMIN_USERNAME are no longer used and can be removed. ' \
                    'Open /admin to create the admin account, or sign in with the one you created.')
end
