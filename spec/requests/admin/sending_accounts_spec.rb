# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin sending account' do
  let(:user) { create_user(email_address: 'owner@example.test') }
  let(:gmail) { { kind: 'gmail', from_address: 'blog@gmail.com', password: 'abcd efgh ijkl mnop' } }

  before { sign_in_as(user) }

  it 'asks to set up an account, and says so on every page until then' do
    get admin_sending_account_path
    expect(response).to redirect_to(new_admin_sending_account_path)
    get admin_root_path
    expect(response.body).to include('Your sites send nothing until you')
  end

  it 'sets up a Gmail account without ever showing the password' do
    post admin_sending_account_path, params: { sending_account: gmail }
    expect(response).to redirect_to(admin_sending_account_path)
    expect(user.reload.sending_account).to have_attributes(host: 'smtp.gmail.com', username: 'blog@gmail.com',
                                                           password: 'abcd efgh ijkl mnop')
    get admin_sending_account_path
    get edit_admin_sending_account_path
    expect(response.body).not_to include('abcd efgh ijkl mnop')
    get admin_root_path
    expect(response.body).not_to include('Your sites send nothing until you')
  end

  it 'shows what is wrong with the form' do
    post admin_sending_account_path, params: { sending_account: { kind: 'smtp', host: '', from_address: 'x' } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Host can&#39;t be blank')
  end

  it 'keeps the password when the field is left blank, and changes it otherwise' do
    account = create_sending_account(user: user)
    patch admin_sending_account_path, params: { sending_account: { from_address: 'new@example.test', password: '' } }
    expect(account.reload).to have_attributes(from_address: 'new@example.test', password: 'smtp password')
    patch admin_sending_account_path, params: { sending_account: { password: 'new password' } }
    expect(account.reload.password).to eq('new password')
  end

  it 'sends a test email to the user through the account' do
    account = create_sending_account(user: user, last_error: 'old error')
    post send_test_admin_sending_account_path
    expect(flash[:notice]).to eq('Test email sent to owner@example.test.')
    mail = ActionMailer::Base.deliveries.last
    expect(mail).to have_attributes(to: ['owner@example.test'], from: ['sender@example.test'])
    expect(mail.delivery_method.settings[:address]).to eq('smtp.example.test')
    expect(account.reload).to have_attributes(verified_at: be_present, last_error: nil)
  end

  it 'shows and records why a test email failed' do
    account = create_sending_account(user: user)
    allow(SendingAccountMailer).to receive(:test_email).and_raise(Net::OpenTimeout, 'execution expired')
    post send_test_admin_sending_account_path
    expect(flash[:alert]).to eq('Test email failed: execution expired')
    expect(account.reload.verified_at).to be_nil
  end

  it 'records a failure from the SMTP server on the account' do
    account = create_sending_account(user: user)
    allow(Mail::TestMailer).to receive(:new).and_wrap_original do |original, settings|
      original.call(settings).tap { |m| allow(m).to receive(:deliver!).and_raise(Net::SMTPAuthenticationError, '535 Bad login') }
    end
    post send_test_admin_sending_account_path
    follow_redirect!
    expect(response.body).to include('Test email failed: 535 Bad login')
    expect(account.reload.last_error).to eq('535 Bad login')
  end

  it 'says when the password must be entered again' do
    create_sending_account(user: user).set(password_ciphertext: 'not readable')
    get admin_sending_account_path
    expect(response.body).to include("Can't be read")
  end

  it 'removes the account' do
    create_sending_account(user: user)
    delete admin_sending_account_path
    expect(response).to redirect_to(new_admin_sending_account_path)
    expect(SendingAccount.count).to eq(0)
  end

  it "shows only the user's own account" do
    create_sending_account(user: create_user(role: 'user', email_address: 'other@example.test'),
                           from_address: 'other-sender@example.test')
    get admin_sending_account_path
    expect(response).to redirect_to(new_admin_sending_account_path)
    get new_admin_sending_account_path
    expect(response.body).not_to include('other-sender@example.test')
  end

  it "shows a site's sender, or that it sends nothing" do
    site = create_site(user: user, name: 'My Blog')
    get admin_site_path(site)
    expect(response.body).to include('My Blog &lt;sender@example.test&gt;')
    user.sending_account.destroy
    get admin_site_path(site)
    expect(response.body).to include('Nothing is sent: you have no usable sending account.')
  end
end
