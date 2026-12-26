# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin site ownership' do
  let(:owner) { create_user(email_address: 'owner@example.test', role: 'owner') }
  let(:user) { create_user(email_address: 'user@example.test', role: 'user') }
  let!(:owners_site) { create_site(user: owner, name: 'Owner Blog') }
  let!(:users_site) { create_site(user: user, name: 'User Blog') }

  context 'when signed in as a user' do
    before { sign_in_as(user) }

    it 'lists only their own sites, without background jobs' do
      get admin_root_path
      expect(response.body).to include('User Blog')
      expect(response.body).not_to include('Owner Blog', 'Background jobs', '<th>Owner</th>')
    end

    it "doesn't find someone else's site or its subscribers" do
      subscriber = create_subscriber(site: owners_site)
      [admin_site_path(owners_site), edit_admin_site_path(owners_site), admin_site_subscribers_path(owners_site),
       admin_site_subscribers_path(owners_site, format: :csv)].each do |path|
        get path
        expect(response).to have_http_status(:not_found), path
      end
      delete admin_site_subscriber_path(owners_site, subscriber)
      expect(response).to have_http_status(:not_found)
      expect(Subscriber.where(id: subscriber.id)).to exist
    end

    it "can't change or check someone else's site" do
      patch admin_site_path(owners_site), params: { site: { name: 'Taken' } }
      expect(response).to have_http_status(:not_found)
      post check_admin_site_path(owners_site)
      expect(response).to have_http_status(:not_found)
      expect(owners_site.reload.name).to eq('Owner Blog')
    end

    it 'owns the sites they add, whatever the form says' do
      post admin_sites_path, params: { site: {
        slug: 'mine', name: 'Mine', url: 'https://mine.example.test', feed_url: 'https://mine.example.test/feed.xml',
        user_id: owner.id.to_s
      } }
      expect(Site.find_by(slug: 'mine').user).to eq(user)
    end
  end

  context 'when signed in as the owner' do
    before { sign_in_as(owner) }

    it 'lists every site with its owner, and background jobs' do
      get admin_root_path
      expect(response.body).to include('Owner Blog', 'User Blog', '<th>Owner</th>', 'user@example.test',
                                       'Background jobs')
    end

    it "manages other users' sites" do
      get admin_site_path(users_site)
      expect(response).to have_http_status(:ok)
    end
  end

  it 'leaves out the owner column while every site has the same owner' do
    users_site.destroy
    sign_in_as(owner)
    get admin_root_path
    expect(response.body).not_to include('<th>Owner</th>')
  end
end
