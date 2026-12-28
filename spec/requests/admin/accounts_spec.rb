# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin account' do
  let(:user) { create_user }
  let(:new_password) { 'a different long password' }

  before do
    user.sessions.create!(ip_address: '192.0.2.1')
    sign_in_as(user)
  end

  def change(current: Auth::PASSWORD, password: new_password, confirmation: password)
    patch admin_account_path, params: { current_password: current, password: password,
                                        password_confirmation: confirmation }
  end

  it 'shows the account' do
    get edit_admin_account_path
    expect(response.body).to include(user.email_address, 'Change password')
  end

  it 'changes the password and signs out other browsers' do
    change
    expect(response).to redirect_to(edit_admin_account_path)
    expect(user.reload.authenticate(new_password)).to be_truthy
    expect(user.sessions.count).to eq(1)
    get edit_admin_account_path
    expect(response).to have_http_status(:ok)
  end

  it 'needs the current password' do
    change(current: 'wrong password')
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Current password is wrong.')
    expect(user.reload.authenticate(Auth::PASSWORD)).to be_truthy
  end

  it 'refuses a new password without a confirmation' do
    patch admin_account_path, params: { current_password: Auth::PASSWORD, password: new_password }
    expect(response.body).to include('Password confirmation doesn&#39;t match')
    expect(user.reload.authenticate(Auth::PASSWORD)).to be_truthy
  end

  it 'stops after too many wrong current passwords' do
    10.times { change(current: 'wrong password') }
    change
    expect(response).to have_http_status(:too_many_requests)
    expect(user.reload.authenticate(Auth::PASSWORD)).to be_truthy
  end

  it 'refuses a blank, short or mismatched new password' do
    change(password: '')
    expect(response.body).to include('New password can&#39;t be blank.')
    change(password: 'short')
    expect(response.body).to include('Password is too short')
    change(confirmation: 'something else')
    expect(response.body).to include('Password confirmation doesn&#39;t match')
    expect(user.reload.authenticate(Auth::PASSWORD)).to be_truthy
  end
end
