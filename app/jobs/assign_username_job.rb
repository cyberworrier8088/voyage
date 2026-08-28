# frozen_string_literal: true

# Assigns a public-profile username via Slack lookup (Usernames.suggest_for)
# after onboarding, off the request thread since it calls an external API.
# profile_visible? requires a username, so the delay just leaves the profile
# unpublished until this runs.
class AssignUsernameJob < ApplicationJob
  queue_as :default

  # If 5 tries can't find a free name, it's not a contention problem — leave
  # the account without a public page until the user picks one themselves.
  MAX_TRIES = 5

  discard_on ActiveJob::DeserializationError, ActiveRecord::RecordNotFound

  def perform(user_id:)
    user = User.find_by(id: user_id)
    return if user.blank? || user.username.present?

    user.update!(username: Usernames.suggest_for(user))
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
    # Two people can be handed the same suggestion in the same second;
    # the unique index catches it and the retry picks the next candidate.
    if executions < MAX_TRIES
      Rails.logger.info("[usernames] retrying suggestion for user #{user_id}: #{e.message}")
      retry_job wait: 5.seconds
    else
      ErrorReport.record(source: self.class.name, error: e,
                         message: "no username assigned after #{MAX_TRIES} attempts",
                         subject: user)
    end
  end
end
