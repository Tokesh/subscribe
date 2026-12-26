# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PostMailer do
  let(:site) { create_site(name: 'Test Blog', slug: 'blog') }
  let(:subscriber) { create_subscriber(site: site, state: 'confirmed', email: 'reader@example.test') }
  let(:post) do
    site.posts.create!(entry_id: 'e1', title: 'New post', url: 'https://blog.example.test/new.html',
                       summary: 'A short summary.')
  end
  let(:mail) { described_class.new_post(Delivery.create!(post: post, subscriber: subscriber).id.to_s) }

  it 'is addressed from the site to the reader, with the post title' do
    expect(mail).to have_attributes(to: ['reader@example.test'], subject: 'New post')
    expect(mail[:from].display_names).to eq(['Test Blog'])
  end

  it "goes through the owner's sending account" do
    expect(mail.from).to eq(['sender@example.test'])
    expect(mail.delivery_method.settings).to include(address: 'smtp.example.test', port: 587, enable_starttls: true,
                                                     user_name: 'sender@example.test', password: 'smtp password')
  end

  it 'includes the summary, a link and an unsubscribe link' do
    text = mail.text_part.body.decoded
    expect(text).to include('A short summary.', 'https://blog.example.test/new.html')
    token = CGI.unescape(text[/unsubscribe\?token=(\S+)/, 1])
    expect(Subscriber.find_signed(token, purpose: 'unsubscribe')).to eq(subscriber)
  end

  it 'supports one-click unsubscribe' do
    expect(mail['List-Unsubscribe'].value).to match(%r{\A<http://example.com/unsubscribe\?token=\S+>\z})
    expect(mail['List-Unsubscribe-Post'].value).to eq('List-Unsubscribe=One-Click')
    expect(mail['List-Id'].value).to eq('<blog.example.com>')
  end
end
