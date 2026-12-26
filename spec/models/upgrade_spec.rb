# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Upgrade do
  # Sites written by a version without owners, bypassing validation.
  def create_orphan_site
    create_site.tap { |site| site.unset(:user_id) }
  end

  it 'gives sites without an owner to the owner, and changes nothing the second time' do
    owner = create_user(role: 'owner')
    orphan = create_orphan_site
    other = create_site(user: create_user(role: 'user'))
    described_class.run
    expect(orphan.reload.user).to eq(owner)
    expect { described_class.run }.not_to(change { [orphan.reload.updated_at, other.reload.user_id] })
  end

  it 'waits for setup when there is no owner yet' do
    orphan = create_orphan_site
    User.delete_all
    described_class.run
    expect(orphan.reload.user_id).to be_nil
  end
end
