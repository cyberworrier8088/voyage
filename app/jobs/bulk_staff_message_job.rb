# frozen_string_literal: true

class BulkStaffMessageJob < ApplicationJob
  queue_as :default

  def perform(user_ids:, text:, from_id:)
    from = User.find_by(id: from_id) or return

    # Per-user rescue: a retry of the whole job would message everyone before the failure twice.
    User.where(id: user_ids).find_each do |user|
      Notices.staff_message(user, text: text, from: from)
    rescue StandardError => e
      Sentry.capture_exception(e, extra: { user_id: user.id })
    end
  end
end
