# frozen_string_literal: true

# Google's OAuth and Gmail API endpoints, stubbed with WebMock.
module Google
  RSpec.shared_context 'with a Google OAuth client' do
    around do |example|
      ENV['GOOGLE_CLIENT_ID'] = 'client-id.apps.googleusercontent.com'
      ENV['GOOGLE_CLIENT_SECRET'] = 'client-secret'
      example.run
    ensure
      ENV.delete('GOOGLE_CLIENT_ID')
      ENV.delete('GOOGLE_CLIENT_SECRET')
    end
  end

  def id_token(email: 'blog@gmail.com', verified: true, aud: 'client-id.apps.googleusercontent.com',
               iss: 'https://accounts.google.com')
    claims = Base64.urlsafe_encode64({ iss: iss, aud: aud, email: email, email_verified: verified }.to_json,
                                     padding: false)
    "header.#{claims}.signature"
  end

  def token_response(scope: "openid email #{GoogleOauth::SEND_SCOPE}", **overrides)
    { access_token: 'access-1', expires_in: 3599, refresh_token: 'refresh-1', scope: scope,
      id_token: id_token }.merge(overrides)
  end

  def stub_google_token(status: 200, body: token_response)
    stub_request(:post, GoogleOauth::TOKEN_URL)
      .to_return(status: status, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  def stub_google_revoke(status: 200)
    stub_request(:post, GoogleOauth::REVOKE_URL).to_return(status: status)
  end

  def stub_gmail_send(status: 200, message: nil)
    body = message ? { error: { code: status, message: message } } : { id: 'sent-1' }
    stub_request(:post, GmailDelivery::SEND_URL)
      .to_return(status: status, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  def create_gmail_connection(user:, **attributes)
    SendingAccount.create!({ user: user, kind: 'gmail_oauth', from_address: 'blog@gmail.com',
                             refresh_token: 'refresh-1', access_token: 'access-1',
                             access_token_expires_at: 1.hour.from_now }.merge(attributes))
  end
end
