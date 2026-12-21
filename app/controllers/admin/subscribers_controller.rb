# frozen_string_literal: true

module Admin
  class SubscribersController < BaseController
    PER_PAGE = 50

    before_action :load_site

    def index
      respond_to do |format|
        format.html { paginate }
        format.csv do
          send_data SubscriberExport.new(scope).to_csv, filename: "#{@site.slug}-subscribers.csv", type: 'text/csv'
        end
      end
    end

    # Forgets the address entirely, for example when its owner asks to be removed.
    def destroy
      subscriber = @site.subscribers.find(params.expect(:id))
      subscriber.destroy
      redirect_to admin_site_subscribers_path(@site, state: params[:state], q: params[:q]),
                  notice: "Deleted #{subscriber.email}."
    end

    private

    def scope
      scope = @site.subscribers.order_by(created_at: :desc)
      scope = scope.where(state: params[:state]) if Subscriber::STATES.include?(params[:state])
      query = Subscriber.normalize_email(params[:q])
      scope = scope.where(email: /#{Regexp.escape(query)}/) if query.present?
      scope
    end

    def paginate
      @page = [params[:page].to_i, 1].max
      @subscribers = scope.skip((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
      @next_page = @subscribers.size > PER_PAGE
      @subscribers = @subscribers.first(PER_PAGE)
    end
  end
end
