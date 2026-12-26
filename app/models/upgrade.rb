# frozen_string_literal: true

# Data changes for databases created by earlier versions. Mongoid has no migrations, so each step is idempotent
# and they all run on every start (see bin/docker-entrypoint) and after first-run setup. Add new steps at the end.
module Upgrade
  STEPS = %i[assign_sites_to_owner].freeze

  def self.run
    STEPS.each { |step| send(step) }
  end

  # Sites from before sites had owners, or added from the console before setup, go to the owner.
  def self.assign_sites_to_owner
    owner = User.owner
    # Without an owner these sites fail validation, so they are updated in place.
    Site.where(user_id: nil).update_all(user_id: owner.id) if owner # rubocop:disable Rails/SkipsModelValidations
  end
end
