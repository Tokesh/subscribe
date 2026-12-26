# frozen_string_literal: true

# A signed-in browser. Deleting it signs that browser out.
class Session
  include Mongoid::Document
  include Mongoid::Timestamps

  field :ip_address, type: String
  field :user_agent, type: String

  belongs_to :user

  index({ user_id: 1 })
end
