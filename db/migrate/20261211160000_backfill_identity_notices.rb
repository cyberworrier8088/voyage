# frozen_string_literal: true

# The identity banner was replaced by a bell notice that is only created at sign-in or a
# verification refresh, so members who were already unverified need theirs created here.
class BackfillIdentityNotices < ActiveRecord::Migration[8.1]
  def up
    User.where(onboarding_step: User.onboarding_steps[:done], ysws_eligible: false).find_each(&:sync_identity_notice!)
  end

  def down; end
end
