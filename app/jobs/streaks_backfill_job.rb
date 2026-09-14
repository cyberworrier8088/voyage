# frozen_string_literal: true

# Up to fourteen Hackatime API calls, so it only ever runs off the request thread.
class StreaksBackfillJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(user_id)
    Streaks::Backfill.call(User.find(user_id))
  end
end
