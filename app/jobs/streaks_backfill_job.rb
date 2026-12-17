# frozen_string_literal: true

# Up to fourteen Hackatime API calls, so it only ever runs off the request thread.
class StreaksBackfillJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  REFETCH_DAYS = 7

  # `refetch` rewrites the stored days of the last week: a newly linked project adds time to days Backfill skips.
  def perform(user_id, refetch: false)
    user = User.find(user_id)
    Streaks::Refetch.call(user, days: REFETCH_DAYS) if refetch
    Streaks::Backfill.call(user)
  end
end
