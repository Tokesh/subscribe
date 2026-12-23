# frozen_string_literal: true

# Unsubscribes an address. Mail clients POST here directly for one-click unsubscribe (RFC 8058).
class UnsubscribesController < ApplicationController
  skip_forgery_protection only: :create
  before_action :load_subscriber

  def show; end

  def create
    @subscriber.unsubscribe!
    render :done
  end

  private

  def load_subscriber
    id = Subscriber.signed_id(params[:token], purpose: 'unsubscribe')
    return not_found unless id

    # A genuine link for an address deleted since, after unsubscribing or by the admin: it gets no more email.
    @subscriber = Subscriber.where(id: id).first
    render :gone unless @subscriber
  end
end
