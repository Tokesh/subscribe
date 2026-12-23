# frozen_string_literal: true

# Confirms an address. GET only shows a button, because mail scanners follow links in emails.
class ConfirmationsController < ApplicationController
  before_action :load_subscriber

  def show; end

  def create
    @subscriber.confirm!
    render :done
  end

  private

  def load_subscriber
    @subscriber = Subscriber.find_signed(params[:token], purpose: 'confirmation')
    # An unsubscribed address needs a new confirmation email, not a link from before it unsubscribed.
    render :expired, status: :not_found if @subscriber.nil? || @subscriber.unsubscribed?
  end
end
