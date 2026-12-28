# frozen_string_literal: true

require 'net/http'

# Google's OAuth endpoints, for a Gmail account that sends through the Gmail API with only the gmail.send scope.
# One OAuth client serves the whole instance, set in GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET.
module GoogleOauth
  class Error < StandardError; end
  # Google no longer accepts the refresh token (revoked, expired, or the password changed): connect again.
  class InvalidGrant < Error; end

  AUTHORIZE_URL = 'https://accounts.google.com/o/oauth2/v2/auth'
  TOKEN_URL = 'https://oauth2.googleapis.com/token'
  REVOKE_URL = 'https://oauth2.googleapis.com/revoke'
  SEND_SCOPE = 'https://www.googleapis.com/auth/gmail.send'
  # openid and email only to learn the connected address; gmail.send can send but not read the mailbox.
  SCOPES = ['openid', 'email', SEND_SCOPE].freeze
  ISSUERS = %w[https://accounts.google.com accounts.google.com].freeze
  TIMEOUT = 10
  NETWORK_ERRORS = [SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse,
                    IOError].freeze

  # What Google granted. Users can untick scopes on Google's screen, so the granted ones are checked.
  Grant = Data.define(:email, :email_verified, :scopes, :refresh_token, :access_token, :expires_at) do
    def can_send?
      scopes.include?(SEND_SCOPE)
    end
  end
  Token = Data.define(:access_token, :expires_at)

  class << self
    def configured?
      client_id.present? && client_secret.present?
    end

    # prompt=consent makes Google return a refresh token on every connection, not only the first.
    def authorize_url(state:, code_challenge:, redirect_uri:)
      query = { client_id: client_id, redirect_uri: redirect_uri, response_type: 'code', scope: SCOPES.join(' '),
                access_type: 'offline', prompt: 'consent', include_granted_scopes: 'false', state: state,
                code_challenge: code_challenge, code_challenge_method: 'S256' }
      "#{AUTHORIZE_URL}?#{query.to_query}"
    end

    def exchange(code:, code_verifier:, redirect_uri:)
      body = token_request(grant_type: 'authorization_code', code: code, code_verifier: code_verifier,
                           redirect_uri: redirect_uri)
      claims = id_token_claims(body['id_token'])
      Grant.new(email: claims['email'].to_s.downcase, email_verified: [true, 'true'].include?(claims['email_verified']),
                scopes: body['scope'].to_s.split, refresh_token: body['refresh_token'],
                access_token: body['access_token'], expires_at: expires_at(body))
    end

    def refresh(refresh_token)
      body = token_request(grant_type: 'refresh_token', refresh_token: refresh_token)
      Token.new(access_token: body['access_token'], expires_at: expires_at(body))
    end

    # Best effort: true when Google revoked the token. Disconnecting goes ahead either way.
    def revoke(token)
      post_form(REVOKE_URL, { token: token }, timeout: 5).is_a?(Net::HTTPSuccess)
    rescue Error
      false
    end

    private

    def client_id
      ENV.fetch('GOOGLE_CLIENT_ID', nil)
    end

    def client_secret
      ENV.fetch('GOOGLE_CLIENT_SECRET', nil)
    end

    def token_request(params)
      response = post_form(TOKEN_URL, params.merge(client_id: client_id, client_secret: client_secret))
      body = parse(response)
      return body if response.is_a?(Net::HTTPSuccess)
      raise InvalidGrant, body['error_description'] || 'invalid_grant' if body['error'] == 'invalid_grant'

      detail = body['error_description'] || body['error']
      raise Error, "Google answered #{response.code}#{": #{detail}" if detail}"
    end

    def post_form(url, params, timeout: TIMEOUT)
      uri = URI(url)
      request = Net::HTTP::Post.new(uri)
      request.set_form_data(params)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: timeout, read_timeout: timeout) do |http|
        http.request(request)
      end
    rescue *NETWORK_ERRORS => e
      raise Error, "Google didn't answer: #{e.class}"
    end

    def parse(response)
      JSON.parse(response.body.to_s)
    rescue JSON::ParserError
      {}
    end

    # The ID token comes straight from Google's token endpoint over TLS, so its signature needn't be checked, but
    # its issuer and audience still are (OpenID Connect Core 3.1.3.7).
    def id_token_claims(id_token)
      claims = JSON.parse(Base64.urlsafe_decode64(id_token.to_s.split('.')[1].to_s))
      raise Error, "Google's answer had no readable ID token" unless claims.is_a?(Hash)
      raise Error, "Google's ID token wasn't issued to this app" unless id_token_for_us?(claims)

      claims
    rescue ArgumentError, JSON::ParserError
      raise Error, "Google's answer had no readable ID token"
    end

    def id_token_for_us?(claims)
      ISSUERS.include?(claims['iss']) && Array(claims['aud']).include?(client_id) &&
        (Array(claims['aud']).one? || claims['azp'] == client_id)
    end

    def expires_at(body)
      Time.current + body['expires_in'].to_i.seconds
    end
  end
end
