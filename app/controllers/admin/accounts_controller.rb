# frozen_string_literal: true

module Admin
  # The signed-in user's password. Changing it signs out every other browser.
  class AccountsController < BaseController
    before_action { @user = Current.user }

    def edit; end

    def update
      error = password_error
      return refuse(error) if error
      return render :edit, status: :unprocessable_content unless @user.update(password_params)

      @user.sessions.where(:id.ne => Current.session.id).delete_all
      redirect_to edit_admin_account_path, notice: 'Password changed. Other browsers were signed out.'
    end

    private

    def password_error
      if !@user.authenticate(params[:current_password].to_s)
        'Current password is wrong.'
      elsif params[:password].blank?
        "New password can't be blank."
      end
    end

    def password_params
      params.permit(:password, :password_confirmation)
    end

    def refuse(message)
      @user.errors.add(:base, message)
      render :edit, status: :unprocessable_content
    end
  end
end
