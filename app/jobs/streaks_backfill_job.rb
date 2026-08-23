# frozen_string_literal: true

# Walks the participant's recent Hackatime days and rebuilds the streak from
# them. Up to fourteen API calls, so it only ever runs off the request: the
# refresh button answers with what came back in one trip, this follows after.
class StreaksBackfillJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(user_id)
    Streaks::Backfill.call(User.find(user_id))
  end
end
