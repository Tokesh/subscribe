# frozen_string_literal: true

module Admin
  class SitesController < BaseController
    before_action :load_site, only: %i[show edit update check]

    def index
      @sites = Site.visible_to(Current.user).order_by(name: :asc).includes(:user).to_a
      @counts = subscriber_counts(@sites.map(&:id))
      @show_owners = @sites.map(&:user_id).uniq.size > 1
      load_jobs if Current.user.admin?
    end

    def show
      @counts = Subscriber::STATES.index_with { |state| @site.subscribers.where(state: state).count }
      @posts = @site.posts.order_by(published_at: :desc).limit(20).to_a
    end

    def new
      @site = Current.user.sites.new
    end

    def edit; end

    def create
      @site = Current.user.sites.new(site_params(:slug))
      if @site.save
        redirect_to admin_site_path(@site),
                    notice: 'Site added. The first feed read records existing posts without emailing them.'
      else
        render :new, status: :unprocessable_content
      end
    end

    # The slug can't change: the site's form posts to it.
    def update
      if @site.update(site_params)
        redirect_to admin_site_path(@site), notice: 'Site saved.'
      else
        render :edit, status: :unprocessable_content
      end
    end

    def check
      FeedCheck.new(@site).run
      error = @site.reload.feed_error
      redirect_to admin_site_path(@site), error ? { alert: "Feed check failed: #{error}" } : { notice: 'Feed checked.' }
    end

    private

    def site_params(*extra)
      params.expect(site: [:name, :url, :feed_url, :origins_text, *extra])
    end

    # { [site_id, state] => count }, for the given sites only.
    def subscriber_counts(site_ids)
      match = { '$match' => { site_id: { '$in' => site_ids } } }
      group = { '$group' => { _id: { site: '$site_id', state: '$state' }, n: { '$sum' => 1 } } }
      Subscriber.collection.aggregate([match, group]).to_h do |row|
        [[row['_id']['site'], row['_id']['state']], row['n']]
      end
    end

    # Background jobs serve every site, so only admins see them.
    def load_jobs
      failed = Delayed::Job.where(:failed_at.ne => nil)
      @jobs = { queued: Delayed::Job.where(failed_at: nil).count, failed: failed.count }
      @failed_jobs = failed.order_by(failed_at: :desc).limit(5).to_a
    end
  end
end
