# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin Connect Gmail' do
  let(:user) { create_user(email_address: 'owner@example.test') }
  let(:callback_url) { callback_admin_google_connection_url }

  before { sign_in_as(user) }

  context 'without a Google OAuth client' do
    it 'hides the button and refuses the flow' do
      get new_admin_sending_account_path
      expect(response.body).not_to include('Connect Gmail')
      post admin_google_connection_path
      expect(response).to have_http_status(:not_found)
    end
  end

  context 'with a Google OAuth client' do
    include_context 'with a Google OAuth client'

    def start
      post admin_google_connection_path
      Rack::Utils.parse_query(URI(response.location).query)['state']
    end

    it 'sends the user to Google with a state and a PKCE challenge' do
      get new_admin_sending_account_path
      expect(response.body).to include('Connect Gmail')
      post admin_google_connection_path
      expect(response.location).to start_with(GoogleOauth::AUTHORIZE_URL)
      query = Rack::Utils.parse_query(URI(response.location).query)
      expect(query).to include('redirect_uri' => callback_url, 'code_challenge_method' => 'S256',
                               'state' => be_present, 'code_challenge' => be_present)
    end

    it 'connects Gmail, without ever showing the tokens' do
      stub = stub_google_token
      get callback_admin_google_connection_path, params: { state: start, code: 'code-1' }
      expect(response).to redirect_to(admin_sending_account_path)
      expect(stub.with(body: hash_including('redirect_uri' => callback_url))).to have_been_requested
      expect(user.reload.sending_account).to have_attributes(kind: 'gmail_oauth', from_address: 'blog@gmail.com',
                                                             refresh_token: 'refresh-1', usable?: true)
      follow_redirect!
      expect(response.body).to include('Gmail, connected', 'Working', 'Disconnect Gmail')
      expect(response.body).not_to include('refresh-1', 'access-1')
    end

    it 'replaces an SMTP account' do
      create_sending_account(user: user)
      get admin_sending_account_path
      expect(response.body).to include('Connect Gmail instead')
      stub_google_token
      get callback_admin_google_connection_path, params: { state: start, code: 'code-1' }
      expect(user.reload.sending_account).to have_attributes(kind: 'gmail_oauth', host: nil, username: nil,
                                                             password: nil)
      expect(SendingAccount.count).to eq(1)
    end

    it 'revokes the token it replaces when connecting again' do
      create_gmail_connection(user: user, refresh_token: 'refresh-0', disconnected_at: 1.day.ago)
      stub_google_token
      revoke = stub_google_revoke
      get callback_admin_google_connection_path, params: { state: start, code: 'code-1' }
      expect(revoke.with(body: { token: 'refresh-0' })).to have_been_requested
      expect(user.reload.sending_account).to have_attributes(refresh_token: 'refresh-1', disconnected_at: nil)
    end

    it 'refuses a state that was already used' do
      stub_google_token
      state = start
      get callback_admin_google_connection_path, params: { state: state, code: 'code-1' }
      user.sending_account.destroy
      get callback_admin_google_connection_path, params: { state: state, code: 'code-1' }
      expect(response).to redirect_to(new_admin_sending_account_path)
      expect(flash[:alert]).to eq('That trip to Google expired or was already used. Try again.')
      expect(user.reload.sending_account).to be_nil
    end

    it "refuses another user's state" do
      other = create_user(role: 'user', email_address: 'other@example.test')
      state = OauthState.issue(other).state
      get callback_admin_google_connection_path, params: { state: state, code: 'code-1' }
      expect(flash[:alert]).to include('expired or was already used')
      expect(a_request(:post, GoogleOauth::TOKEN_URL)).not_to have_been_made
    end

    it 'refuses a grant without the sending scope, and revokes it' do
      stub_google_token(body: token_response(scope: 'openid email'))
      revoke = stub_google_revoke
      get callback_admin_google_connection_path, params: { state: start, code: 'code-1' }
      expect(flash[:alert]).to eq("Allow sending email on Google's screen, then try again.")
      expect(revoke).to have_been_requested
      expect(user.reload.sending_account).to be_nil
    end

    it 'refuses an address Google has not verified' do
      stub_google_token(body: token_response(id_token: id_token(verified: false)))
      stub_google_revoke
      get callback_admin_google_connection_path, params: { state: start, code: 'code-1' }
      expect(flash[:alert]).to eq('Google has not verified that address.')
    end

    it 'refuses an address it cannot send from, and revokes the token' do
      stub_google_token(body: token_response(id_token: id_token(email: 'not-an-address')))
      revoke = stub_google_revoke
      get callback_admin_google_connection_path, params: { state: start, code: 'code-1' }
      expect(flash[:alert]).to start_with("Gmail wasn't connected: From address")
      expect(revoke).to have_been_requested
      expect(user.reload.sending_account).to be_nil
    end

    it 'says when the user turned Google down' do
      get callback_admin_google_connection_path, params: { state: start, error: 'access_denied' }
      expect(flash[:alert]).to eq("Gmail wasn't connected.")
    end

    it 'says when Google refuses the code' do
      stub_google_token(status: 400, body: { error: 'invalid_grant', error_description: 'Bad Request' })
      get callback_admin_google_connection_path, params: { state: start, code: 'stale' }
      expect(flash[:alert]).to eq("Google didn't connect Gmail: Bad Request")
    end

    it 'says a connection stopped working, and offers to connect again' do
      create_gmail_connection(user: user, disconnected_at: Time.current, last_error: SendingAccount::RECONNECT)
      get admin_sending_account_path
      expect(response.body).to include('Stopped working', 'Connect again')
      expect(response.body).not_to include('>Edit<')
      get admin_root_path
      expect(response.body).to include('Your sites send nothing until you')
    end

    it 'has nothing to edit on a connected Gmail' do
      create_gmail_connection(user: user)
      get edit_admin_sending_account_path
      expect(response).to redirect_to(admin_sending_account_path)
      patch admin_sending_account_path, params: { sending_account: { kind: 'smtp', host: 'evil.test' } }
      expect(user.reload.sending_account.kind).to eq('gmail_oauth')
    end

    it 'disconnects Gmail and asks Google to revoke the token' do
      create_gmail_connection(user: user)
      revoke = stub_google_revoke
      delete admin_sending_account_path
      expect(flash[:notice]).to start_with('Gmail disconnected.')
      expect(revoke.with(body: { token: 'refresh-1' })).to have_been_requested
      expect(SendingAccount.count).to eq(0)
    end

    it 'disconnects Gmail even when Google does not answer' do
      create_gmail_connection(user: user)
      stub_request(:post, GoogleOauth::REVOKE_URL).to_timeout
      delete admin_sending_account_path
      expect(SendingAccount.count).to eq(0)
    end
  end

  it 'says when the instance lost its Google OAuth client' do
    create_gmail_connection(user: user)
    get admin_sending_account_path
    expect(response.body).to include("GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET aren't set")
  end

  it 'says when the stored token can no longer be read' do
    ENV['GOOGLE_CLIENT_ID'] = 'id'
    ENV['GOOGLE_CLIENT_SECRET'] = 'secret'
    create_gmail_connection(user: user).set(refresh_token_ciphertext: 'not readable')
    get admin_sending_account_path
    expect(response.body).to include("the stored token can't be read")
  ensure
    ENV.delete('GOOGLE_CLIENT_ID')
    ENV.delete('GOOGLE_CLIENT_SECRET')
  end
end
