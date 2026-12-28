# frozen_string_literal: true

module Admin
  # The signed-in user's sending account, which all of their sites send through.
  class SendingAccountsController < BaseController
    rate_limit to: 5, within: 1.minute, only: :send_test, with: :too_many_requests, name: 'test-email'

    before_action :load_account, except: %i[new create]
    before_action :require_no_account, only: %i[new create]
    # A connected Gmail has nothing to edit: it is connected again or disconnected.
    before_action :refuse_connected_gmail, only: %i[edit update]

    def show; end

    def new
      @account = Current.user.build_sending_account
    end

    def edit; end

    def create
      @account = Current.user.build_sending_account(account_params)
      save_or_render(:new, 'Sending account saved. Send a test email to check it.')
    end

    def update
      @account.assign_attributes(account_params)
      save_or_render(:edit, 'Sending account saved.')
    end

    # Google is asked to revoke a connected Gmail's token too; the account goes even if Google doesn't answer.
    def destroy
      GoogleOauth.revoke(@account.refresh_token) if @account.gmail_oauth? && @account.refresh_token
      @account.destroy
      redirect_to new_admin_sending_account_path,
                  notice: "#{@account.gmail_oauth? ? 'Gmail disconnected' : 'Sending account removed'}. " \
                          'Your sites send nothing until you set one up.'
    end

    # Sends now rather than in the background, so the page can say whether it worked.
    def send_test
      SendingAccountMailer.test_email(@account.id.to_s).deliver_now
      @account.verified!
      redirect_to admin_sending_account_path, notice: "Test email sent to #{Current.user.email_address}."
    rescue *SendingAccount::SENDING_ERRORS, Delivery::Unavailable => e
      redirect_to admin_sending_account_path, alert: "Test email failed: #{e.message.lines.first}"
    end

    private

    def load_account
      @account = Current.user.sending_account
      redirect_to new_admin_sending_account_path unless @account
    end

    def refuse_connected_gmail
      redirect_to admin_sending_account_path if @account.gmail_oauth?
    end

    def require_no_account
      redirect_to admin_sending_account_path if Current.user.sending_account
    end

    # A blank password keeps the stored one: the form never shows it.
    def account_params
      permitted = params.expect(sending_account: %i[kind from_address password host port security username])
      permitted.delete(:password) if permitted[:password].blank?
      permitted
    end

    def save_or_render(template, notice)
      return render template, status: :unprocessable_content unless @account.save

      redirect_to admin_sending_account_path, notice: notice
    end
  end
end
