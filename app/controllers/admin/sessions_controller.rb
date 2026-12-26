# frozen_string_literal: true

module Admin
  class SessionsController < BaseController
    # Failed sign-ins per address and hour, kept in MongoDB so the limit holds across processes.
    MAX_FAILURES = 10

    allow_unauthenticated_access only: %i[new create]
    rate_limit to: 10, within: 1.minute, only: :create, with: :too_many_requests, name: 'sign-in'
    before_action :redirect_to_setup, only: %i[new create]

    def new; end

    def create
      key = attempt_key(params[:email_address])
      return too_many_requests if FailedAttempt.exceeded?(key, MAX_FAILURES)

      user = User.authenticate_by(email_address: params[:email_address], password: params[:password])
      return refuse(key) unless user

      start_new_session_for(user)
      redirect_to after_authentication_url
    end

    def destroy
      terminate_session
      redirect_to new_admin_session_path, notice: 'Signed out.'
    end

    private

    def redirect_to_setup
      redirect_to new_admin_setup_path if User.setup_needed?
    end

    # A digest, so addresses aren't stored with the attempts.
    def attempt_key(email_address)
      "sign-in:#{Digest::SHA256.hexdigest(User.normalize_email(email_address).to_s)}"
    end

    def refuse(key)
      FailedAttempt.record!(key)
      flash.now[:alert] = 'Wrong email address or password.'
      render :new, status: :unprocessable_content
    end
  end
end
