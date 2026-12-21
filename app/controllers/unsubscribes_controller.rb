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
    @subscriber = Subscriber.find_signed(params[:token], purpose: 'unsubscribe')
    raise Mongoid::Errors::DocumentNotFound.new(Subscriber, params[:token]) unless @subscriber
  end
end
