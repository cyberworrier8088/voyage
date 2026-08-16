# frozen_string_literal: true

# Everybody who finished onboarding before `users.username` existed has a nil
# one, so `profile_visible?` is false for them, their public page 404s and the
# account pill in the corner has nowhere to point.
#
# AssignUsernameJob only fires on the advance into `done`, which for these
# accounts already happened. This runs the same job for the accounts it never
# had a chance at.
#
# `perform_now` rather than `perform_later`: the default queue adapter in
# development is in-process, so enqueueing here would drop every job the moment
# `db:migrate` exits. The job asks Slack for a handle when a bot token is
# configured, which is one HTTP call per account, and it soft-fails to the
# character name when there is no token or no match.
class BackfillUsernames < ActiveRecord::Migration[8.1]
  def up
    User.where(username: nil, onboarding_step: User.onboarding_steps[:done]).find_each do |user|
      AssignUsernameJob.perform_now(user_id: user.id)
    end
  end

  # Irreversible on purpose. These are addresses people can already have
  # shared, and FormerUsername would record the removal as a rename.
  def down = raise(ActiveRecord::IrreversibleMigration)
end
