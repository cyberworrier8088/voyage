# frozen_string_literal: true

# The name a public profile answers on, chosen for somebody who has just
# finished onboarding.
#
# A job because the good answer is a Slack call: `Usernames.suggest_for` asks
# the bot for the handle this participant already goes by in the place the
# program lives. A page render never waits on somebody else's API, and the last
# scene of onboarding is not the moment to start.
#
# Nothing is public until this has run, because `profile_visible?` needs a
# username, so the delay costs nothing. The alternative was naming everybody
# from their character name immediately and upgrading later, which would change
# the address of a page after it existed.
class AssignUsernameJob < ApplicationJob
  queue_as :default

  # A cap rather than an open loop. If five goes cannot find a free name the
  # problem is not contention, and the account simply has no public page until
  # somebody picks one on their own page.
  MAX_TRIES = 5

  discard_on ActiveJob::DeserializationError, ActiveRecord::RecordNotFound

  def perform(user_id:)
    user = User.find_by(id: user_id)
    # Never over the top of a name somebody chose. A rename is theirs to make.
    return if user.blank? || user.username.present?

    user.update!(username: Usernames.suggest_for(user))
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
    # Two people finishing in the same second can be handed the same suggestion:
    # `Usernames.available` asks the database and the unique index answers for
    # real. Retrying picks the next number up.
    if executions < MAX_TRIES
      Rails.logger.info("[usernames] retrying suggestion for user #{user_id}: #{e.message}")
      retry_job wait: 5.seconds
    else
      # Out of tries: without a name there is no public page at all, and that
      # is worth a line on the admin's error board, not only in the logs.
      ErrorReport.record(source: self.class.name, error: e,
                         message: "no username assigned after #{MAX_TRIES} attempts",
                         subject: user)
    end
  end
end
