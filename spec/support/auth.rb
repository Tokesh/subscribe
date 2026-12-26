# frozen_string_literal: true

module Auth
  PASSWORD = 'correct horse battery'

  def create_user(**attributes)
    User.create!({ email_address: "admin-#{SecureRandom.hex(4)}@example.test", password: PASSWORD,
                   role: 'owner' }.merge(attributes))
  end

  def sign_in_as(user, password: PASSWORD)
    post admin_session_path, params: { email_address: user.email_address, password: password }
  end
end
