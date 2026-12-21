# frozen_string_literal: true

module Admin
  # HTTP basic authentication with ADMIN_USERNAME and ADMIN_PASSWORD. Without a password the admin pages don't exist.
  class BaseController < ApplicationController
    layout 'admin'
    rate_limit to: 60, within: 1.minute
    before_action :authenticate
    after_action { response.headers['Cache-Control'] = 'no-store' }

    private

    def authenticate
      password = ENV.fetch('ADMIN_PASSWORD', '')
      return not_found if password.empty?

      authenticate_or_request_with_http_basic('Subscribe admin') do |given_name, given_password|
        name_ok = ActiveSupport::SecurityUtils.secure_compare(given_name, ENV.fetch('ADMIN_USERNAME', 'admin'))
        password_ok = ActiveSupport::SecurityUtils.secure_compare(given_password, password)
        name_ok & password_ok
      end
    end

    def load_site
      @site = Site.find_by(slug: params[:site_id] || params[:id])
    end
  end
end
