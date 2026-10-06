# frozen_string_literal: true

class WinBackSweepJob < ApplicationJob
  queue_as :default

  def perform
    WinBack::TRIGGERS.each do |trigger|
      sweep(trigger)
    rescue StandardError => e
      Rails.logger.warn("[win back] #{trigger.key} failed: #{e.message}")
      Sentry.capture_exception(e, extra: { trigger: trigger.key })
    end
  end

  private

  def sweep(trigger)
    now = Time.current
    current = trigger.user_ids.call.to_set
    marked = WinBackMark.where(key: trigger.key).pluck(:user_id).to_set

    WinBackMark.where(key: trigger.key, user_id: (marked - current).to_a).delete_all

    entered = (current - marked).to_a
    return if entered.empty?

    WinBackMark.insert_all(entered.map { |id| { user_id: id, key: trigger.key, marked_at: now } },
                           unique_by: %i[user_id key])

    message(trigger, entered) if trigger.slack
  end

  def message(trigger, user_ids)
    User.where(id: user_ids)
        .where("win_back_messaged_at IS NULL OR win_back_messaged_at <= ?", WinBack::SLACK_AT_MOST_EVERY.ago)
        .find_each do |user|
      user.update_column(:win_back_messaged_at, Time.current) if Notices.win_back(user, trigger)
    end
  end
end
