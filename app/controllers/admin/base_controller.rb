# frozen_string_literal: true

module Admin
  # Admin pages need a signed-in user. Before the first user exists, they lead to the setup page.
  class BaseController < ApplicationController
    include Authentication

    layout 'admin'
    rate_limit to: 60, within: 1.minute
    after_action { response.headers['Cache-Control'] = 'no-store' }

    private

    def too_many_requests
      render plain: 'Too many attempts, please try again later.', status: :too_many_requests
    end

    # Someone else's site is not found, rather than forbidden, so its existence isn't revealed.
    def load_site
      @site = Site.visible_to(Current.user).find_by(slug: params[:site_id] || params[:id])
    end
  end
end
