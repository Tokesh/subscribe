# frozen_string_literal: true

module Admin
  class SessionsController < BaseController
    # Failed sign-ins per hour, kept in MongoDB so the limits hold across processes. Per address and IP, so a
    # stranger who knows the address can't lock its owner out; and a higher ceiling per address, so the password
    # can't be guessed from many IPs either.
    MAX_FAILURES_PER_IP = 10
    MAX_FAILURES = 100

    allow_unauthenticated_access only: %i[new create]
    rate_limit to: 10, within: 1.minute, only: :create, with: :too_many_requests, name: 'sign-in'
    before_action :redirect_to_setup, only: %i[new create]

    def new; end

    def create
      keys = attempt_keys
      return too_many_requests if limited?(keys)

      user = User.authenticate_by(email_address: params[:email_address], password: params[:password])
      return refuse(keys) unless user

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

    def attempt_keys
      { ip: FailedAttempt.sign_in_key(params[:email_address], request.remote_ip),
        address: FailedAttempt.sign_in_key(params[:email_address]) }
    end

    def limited?(keys)
      FailedAttempt.exceeded?(keys[:ip], MAX_FAILURES_PER_IP) || FailedAttempt.exceeded?(keys[:address], MAX_FAILURES)
    end

    def refuse(keys)
      keys.each_value { |key| FailedAttempt.record!(key) }
      flash.now[:alert] = 'Wrong email address or password.'
      render :new, status: :unprocessable_content
    end
  end
end
