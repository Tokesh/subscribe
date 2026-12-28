# frozen_string_literal: true

module Admin
  # Creates the owner on first run. The end of SECRET_KEY_BASE proves the visitor deployed this instance,
  # so a stranger who finds it first can't claim it.
  class SetupsController < BaseController
    SECRET_SUFFIX_LENGTH = 8
    # Across all visitors, not per IP, so the characters can't be guessed from many addresses.
    MAX_FAILURES = 10
    ATTEMPT_KEY = 'setup'

    allow_unauthenticated_access
    rate_limit to: 10, within: 1.minute, only: :create, with: :too_many_requests, name: 'setup'
    before_action :require_setup_needed

    def new
      @user = User.new
    end

    def create
      return too_many_requests if FailedAttempt.exceeded?(ATTEMPT_KEY, MAX_FAILURES)

      @user = User.new(user_params.merge(role: 'owner'))
      return refuse_secret unless secret_suffix_matches?
      return render :new, status: :unprocessable_content unless @user.save

      finish_setup
    rescue Mongo::Error::OperationFailure => e
      raise unless e.code == 11_000 # Someone else finished setup a moment earlier.

      not_found
    end

    private

    def require_setup_needed
      not_found unless User.setup_needed?
    end

    # A missing confirmation counts as blank, since has_secure_password skips the check when it is nil.
    def user_params
      permitted = params.expect(user: %i[email_address password password_confirmation])
      permitted.merge(password_confirmation: permitted[:password_confirmation].to_s)
    end

    def secret_suffix_matches?
      expected = Rails.application.secret_key_base.last(SECRET_SUFFIX_LENGTH)
      given = params[:secret_suffix].to_s.strip
      given.length == SECRET_SUFFIX_LENGTH && ActiveSupport::SecurityUtils.secure_compare(given, expected)
    end

    def finish_setup
      Upgrade.run # Sites added from the console before setup become the owner's.
      start_new_session_for(@user)
      redirect_to admin_root_path, notice: 'Your account is ready.'
    end

    def refuse_secret
      FailedAttempt.record!(ATTEMPT_KEY)
      @secret_error = "These aren't the last #{SECRET_SUFFIX_LENGTH} characters of SECRET_KEY_BASE."
      render :new, status: :unprocessable_content
    end
  end
end
