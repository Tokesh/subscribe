# frozen_string_literal: true

module Admin
  # "Connect Gmail": a trip to Google's OAuth screen and back. Hidden unless the instance has a Google OAuth client.
  class GoogleConnectionsController < BaseController
    rate_limit to: 10, within: 1.minute, only: :create, with: :too_many_requests, name: 'google-connection'

    before_action :require_google

    # A POST from a button, so another site can't send a signed-in user off to Google.
    def create
      redirect_to GmailConnection.start(Current.user, redirect_uri: callback_url), allow_other_host: true
    end

    def callback
      GmailConnection.finish(Current.user, **params.permit(:state, :code, :error).to_h.symbolize_keys,
                                           redirect_uri: callback_url)
      redirect_to admin_sending_account_path, notice: 'Gmail connected. Send a test email to check it.'
    rescue GmailConnection::Refused => e
      redirect_to sending_page, alert: e.message
    end

    private

    def sending_page
      Current.user.sending_account ? admin_sending_account_path : new_admin_sending_account_path
    end

    def require_google
      head :not_found unless GoogleOauth.configured?
    end

    # On the host the user is signed in on, where the session cookie is: each of APP_HOST's names that people
    # sign in on is registered with Google.
    def callback_url
      callback_admin_google_connection_url
    end
  end
end
