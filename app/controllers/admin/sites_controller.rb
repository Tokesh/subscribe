# frozen_string_literal: true

module Admin
  class SitesController < BaseController
    before_action :load_site, only: %i[show edit update check]

    def index
      @sites = Site.order_by(name: :asc).to_a
      @counts = subscriber_counts
      @jobs = { queued: Delayed::Job.where(failed_at: nil).count, failed: Delayed::Job.where(:failed_at.ne => nil).count }
      @failed_jobs = Delayed::Job.where(:failed_at.ne => nil).order_by(failed_at: :desc).limit(5).to_a
    end

    def show
      @counts = Subscriber::STATES.index_with { |state| @site.subscribers.where(state: state).count }
      @posts = @site.posts.order_by(published_at: :desc).limit(20).to_a
      @deliveries = delivery_counts(@posts.map(&:id))
    end

    def new
      @site = Site.new
    end

    def edit; end

    def create
      @site = Site.new(site_params(:slug))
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

    # { [site_id, state] => count }
    def subscriber_counts
      group = { '$group' => { _id: { site: '$site_id', state: '$state' }, n: { '$sum' => 1 } } }
      Subscriber.collection.aggregate([group]).to_h { |row| [[row['_id']['site'], row['_id']['state']], row['n']] }
    end

    # { post_id => { total:, sent: } }
    def delivery_counts(post_ids)
      sent = { '$sum' => { '$cond' => [{ '$ifNull' => ['$sent_at', false] }, 1, 0] } }
      Delivery.collection.aggregate([{ '$match' => { post_id: { '$in' => post_ids } } },
                                     { '$group' => { _id: '$post_id', total: { '$sum' => 1 }, sent: sent } }])
              .to_h { |row| [row['_id'], { total: row['total'], sent: row['sent'] }] }
    end
  end
end
