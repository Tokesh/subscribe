# frozen_string_literal: true

# Settings that moved into the app; old installs may still set them.
retired = {
  'ADMIN_PASSWORD' => 'Open /admin to create the admin account, or sign in with the one you created.',
  'ADMIN_USERNAME' => 'Open /admin to create the admin account, or sign in with the one you created.',
  'SMTP_ADDRESS' => 'Set up the sending account at /admin/sending.',
  'SMTP_PORT' => 'Set up the sending account at /admin/sending.',
  'SMTP_USERNAME' => 'Set up the sending account at /admin/sending.',
  'SMTP_PASSWORD' => 'Set up the sending account at /admin/sending.',
  'MAIL_FROM' => 'Set up the sending account at /admin/sending.'
}.select { |name, _| ENV[name].present? }

if retired.any?
  Rails.logger.warn("#{retired.keys.join(', ')} #{retired.one? ? 'is' : 'are'} no longer used and can be removed. " \
                    "#{retired.values.uniq.join(' ')}")
end
