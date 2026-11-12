# frozen_string_literal: true

# "waiting" polls buyers with a recent order held for their ID, so it can run far more often than the full pass.
# Older waiting orders fall back to the weekly pass, so an ID never submitted isn't polled hourly forever.
class RefreshVerificationsJob < ApplicationJob
  queue_as :default

  WAITING_WINDOW = 14.days

  def perform(scope: "all")
    users = User.where.not(hca_access_token: nil)
    users = if scope == "waiting"
      users.where(id: ShopOrder.awaiting_verification.where(created_at: WAITING_WINDOW.ago..).select(:user_id))
    else
      users.where("verification_checked_at IS NULL OR verification_checked_at < ?", 6.days.ago)
    end

    users.find_each do |user|
      user.refresh_verification!
    rescue StandardError => e
      Sentry.capture_exception(e, extra: { user_id: user.id })
    end
  end
end
