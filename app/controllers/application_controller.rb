# frozen_string_literal: true

class ApplicationController < ActionController::Base
  rescue_from Mongoid::Errors::DocumentNotFound, with: :not_found

  private

  def not_found
    render 'shared/not_found', status: :not_found
  end
end
