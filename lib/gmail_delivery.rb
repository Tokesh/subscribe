# frozen_string_literal: true

require 'net/http'

# An ActionMailer delivery method, :gmail_api, that sends through the Gmail API as a connected Gmail account.
# Its settings name the SendingAccount; the access token is cached on it and refreshed when it runs out.
class GmailDelivery
  class Error < StandardError; end
  # Gmail refused the recipient's address: retrying won't help.
  class RejectedRecipient < Error; end

  SEND_URL = 'https://gmail.googleapis.com/gmail/v1/users/me/messages/send'
  TIMEOUT = 10
  RECIPIENT = /recipient|to header|invalid to/i

  attr_accessor :settings

  def initialize(settings)
    @settings = settings
  end

  def deliver!(mail)
    account = SendingAccount.find(settings.fetch(:account_id))
    response = post(mail, access_token(account))
    # The cached token may have been revoked early: refresh it once.
    response = post(mail, access_token(account, refresh: true)) if response.is_a?(Net::HTTPUnauthorized)
    check(response)
  end

  private

  def access_token(account, refresh: false)
    return account.access_token if !refresh && account.access_token_fresh?

    token = GoogleOauth.refresh(account.refresh_token)
    account.cache_access_token!(token)
    token.access_token
  rescue GoogleOauth::InvalidGrant
    account.disconnected!
    raise Delivery::Unavailable, SendingAccount::RECONNECT
  end

  def post(mail, token)
    uri = URI(SEND_URL)
    request = Net::HTTP::Post.new(uri, 'Authorization' => "Bearer #{token}", 'Content-Type' => 'application/json')
    request.body = { raw: Base64.urlsafe_encode64(mail.encoded) }.to_json
    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(request)
    end
  rescue *GoogleOauth::NETWORK_ERRORS => e
    raise Error, "Gmail didn't answer: #{e.class}"
  end

  def check(response)
    return response if response.is_a?(Net::HTTPSuccess)

    message = error_message(response)
    raise RejectedRecipient, message if response.is_a?(Net::HTTPBadRequest) && message.match?(RECIPIENT)

    # 403 and 429 include Gmail's daily sending limit; the job retries later.
    raise Error, message
  end

  def error_message(response)
    detail = JSON.parse(response.body.to_s).dig('error', 'message')
    "Gmail answered #{response.code}#{": #{detail}" if detail}"
  rescue JSON::ParserError
    "Gmail answered #{response.code}"
  end
end
