# frozen_string_literal: true

# One confirmation email requested on a site, without the address. MongoDB deletes each one after an hour.
class ConfirmationRecord
  include Mongoid::Document

  field :requested_at, type: Time, default: -> { Time.current }

  belongs_to :site

  index({ site_id: 1, requested_at: 1 })
  index({ requested_at: 1 }, expire_after_seconds: 1.hour.to_i)
end
