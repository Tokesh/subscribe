# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GoogleOauth do
  include_context 'with a Google OAuth client'

  it 'is configured only with both the client ID and secret' do
    expect(described_class).to be_configured
    ENV.delete('GOOGLE_CLIENT_SECRET')
    expect(described_class).not_to be_configured
  end

  it 'asks for sending only, offline, with PKCE' do
    url = described_class.authorize_url(state: 's1', code_challenge: 'c1', redirect_uri: 'https://x.test/cb')
    query = Rack::Utils.parse_query(URI(url).query)
    expect(query).to include('scope' => "openid email #{GoogleOauth::SEND_SCOPE}", 'access_type' => 'offline',
                             'prompt' => 'consent', 'state' => 's1', 'code_challenge' => 'c1',
                             'code_challenge_method' => 'S256', 'redirect_uri' => 'https://x.test/cb',
                             'client_id' => 'client-id.apps.googleusercontent.com')
  end

  describe '.exchange' do
    it 'turns the code into a grant with the connected address' do
      stub = stub_google_token(body: token_response(id_token: id_token(email: 'Blog@Gmail.com')))
      grant = described_class.exchange(code: 'code-1', code_verifier: 'v1', redirect_uri: 'https://x.test/cb')
      expect(grant).to have_attributes(email: 'blog@gmail.com', email_verified: true, refresh_token: 'refresh-1',
                                       access_token: 'access-1', can_send?: true)
      expect(stub.with(body: hash_including('code' => 'code-1', 'code_verifier' => 'v1',
                                            'client_secret' => 'client-secret'))).to have_been_requested
    end

    it 'notices a grant without the sending scope' do
      stub_google_token(body: token_response(scope: 'openid email'))
      grant = described_class.exchange(code: 'c', code_verifier: 'v', redirect_uri: 'u')
      expect(grant.can_send?).to be(false)
    end

    it 'refuses an ID token issued to another app' do
      stub_google_token(body: token_response(id_token: id_token(aud: 'someone-else.apps.googleusercontent.com')))
      expect { described_class.exchange(code: 'c', code_verifier: 'v', redirect_uri: 'u') }
        .to raise_error(GoogleOauth::Error, /issued to this app/)
    end

    it 'refuses an ID token from another issuer' do
      stub_google_token(body: token_response(id_token: id_token(iss: 'https://evil.example.test')))
      expect { described_class.exchange(code: 'c', code_verifier: 'v', redirect_uri: 'u') }
        .to raise_error(GoogleOauth::Error, /issued to this app/)
    end

    it 'refuses an answer without a readable ID token' do
      stub_google_token(body: token_response(id_token: 'garbage'))
      expect { described_class.exchange(code: 'c', code_verifier: 'v', redirect_uri: 'u') }
        .to raise_error(GoogleOauth::Error, /ID token/)
    end
  end

  describe '.refresh' do
    it 'returns a new access token' do
      stub_google_token(body: { access_token: 'access-2', expires_in: 3599 })
      freeze_time do
        expect(described_class.refresh('refresh-1')).to have_attributes(access_token: 'access-2',
                                                                        expires_at: 3599.seconds.from_now)
      end
    end

    it 'says when Google no longer accepts the refresh token' do
      stub_google_token(status: 400, body: { error: 'invalid_grant', error_description: 'Token has been revoked.' })
      expect { described_class.refresh('refresh-1') }
        .to raise_error(GoogleOauth::InvalidGrant, 'Token has been revoked.')
    end

    it 'raises an error that can be retried when Google fails' do
      stub_google_token(status: 503, body: { error: 'unavailable' })
      expect { described_class.refresh('r') }.to raise_error(GoogleOauth::Error, 'Google answered 503: unavailable')
    end

    it 'reports an answer that is not JSON' do
      stub_request(:post, GoogleOauth::TOKEN_URL).to_return(status: 502, body: '<html>')
      expect { described_class.refresh('r') }.to raise_error(GoogleOauth::Error, 'Google answered 502')
    end

    it 'raises an error that can be retried when Google does not answer' do
      stub_request(:post, GoogleOauth::TOKEN_URL).to_timeout
      expect { described_class.refresh('r') }.to raise_error(GoogleOauth::Error, /didn't answer/)
    end
  end

  describe '.revoke' do
    it 'tells whether Google revoked the token, without raising' do
      stub_google_revoke
      expect(described_class.revoke('refresh-1')).to be(true)
      stub_request(:post, GoogleOauth::REVOKE_URL).to_timeout
      expect(described_class.revoke('refresh-1')).to be(false)
    end
  end
end
