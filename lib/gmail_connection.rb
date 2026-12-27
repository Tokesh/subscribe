# frozen_string_literal: true

# Connects a user's Gmail through Google's OAuth screen: start sends them there, finish handles their return.
module GmailConnection
  # Shown to the user as is.
  class Refused < StandardError; end

  class << self
    def start(user, redirect_uri:)
      issued = OauthState.issue(user)
      GoogleOauth.authorize_url(state: issued.state, code_challenge: issued.code_challenge, redirect_uri: redirect_uri)
    end

    # The connected account, which replaces any account the user had.
    def finish(user, redirect_uri:, state: nil, code: nil, error: nil)
      raise Refused, "Gmail wasn't connected." if error.present?

      verifier = OauthState.redeem(user, state)
      raise Refused, 'That trip to Google expired or was already used. Try again.' unless verifier

      grant = GoogleOauth.exchange(code: code, code_verifier: verifier, redirect_uri: redirect_uri)
      check(grant)
      connect(user, grant)
    rescue GoogleOauth::Error => e
      raise Refused, "Google didn't connect Gmail: #{e.message}"
    end

    private

    def check(grant)
      problem = if !grant.can_send? then 'Allow sending email on Google\'s screen, then try again.'
                elsif !grant.email_verified then 'Google has not verified that address.'
                elsif grant.refresh_token.blank? then 'Google sent no refresh token. Try again.'
                end
      return unless problem

      GoogleOauth.revoke(grant.refresh_token || grant.access_token)
      raise Refused, problem
    end

    # For example an address the app can't send from. The token goes back to Google rather than stay valid unused.
    def refuse_unsaved(account, grant)
      GoogleOauth.revoke(grant.refresh_token)
      raise Refused, "Gmail wasn't connected: #{account.errors.full_messages.to_sentence}."
    end

    def connect(user, grant)
      account = user.sending_account || user.build_sending_account
      replaced = account.refresh_token if account.gmail_oauth?
      account.connect_gmail(grant)
      refuse_unsaved(account, grant) unless account.save
      GoogleOauth.revoke(replaced) if replaced && replaced != grant.refresh_token
      account
    end
  end
end
