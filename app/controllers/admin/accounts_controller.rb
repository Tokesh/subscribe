# frozen_string_literal: true

module Admin
  # The signed-in user's password. Changing it signs out every other browser.
  class AccountsController < BaseController
    # Wrong current passwords per user and hour, so a browser left signed in can't be used to guess it.
    MAX_FAILURES = 10

    before_action { @user = Current.user }

    def edit; end

    def update
      return too_many_requests if FailedAttempt.exceeded?(attempt_key, MAX_FAILURES)

      error = password_error
      return refuse(error) if error
      return render :edit, status: :unprocessable_content unless @user.update(password_params)

      @user.sessions.where(:id.ne => Current.session.id).delete_all
      redirect_to edit_admin_account_path, notice: 'Password changed. Other browsers were signed out.'
    end

    private

    def password_error
      if !@user.authenticate(params[:current_password].to_s)
        FailedAttempt.record!(attempt_key)
        'Current password is wrong.'
      elsif params[:password].blank?
        "New password can't be blank."
      end
    end

    # A missing confirmation counts as blank, since has_secure_password skips the check when it is nil.
    def password_params
      params.permit(:password).merge(password_confirmation: params[:password_confirmation].to_s)
    end

    def attempt_key
      "account-password:#{@user.id}"
    end

    def refuse(message)
      @user.errors.add(:base, message)
      render :edit, status: :unprocessable_content
    end
  end
end
