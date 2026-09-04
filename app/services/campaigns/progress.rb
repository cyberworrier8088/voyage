# frozen_string_literal: true

module Campaigns
  # Consumes one qualifying act into the user's active campaign, if it has
  # one and the current step wants this kind of act. Rescued wholesale: a
  # campaign bug must never break the ship/comment/follow that triggered it.
  module Progress
    def self.record!(user:, kind:, subject:)
      enrollment = user.campaign_enrollments.active
                       .joins(:campaign).merge(Campaign.published).first
      return if enrollment.nil?

      step_done = nil
      campaign_done = false

      enrollment.with_lock do
        step = enrollment.current_step
        break unless step && step.kind == kind.to_s

        begin
          enrollment.step_actions.create!(campaign_step: step, kind: step.kind, subject: subject)
        rescue ActiveRecord::RecordNotUnique
          # This subject was already consumed by this campaign (a reshipped
          # project, a second comment on the same page): it counts once.
          break
        end

        next if enrollment.progress_on(step) < step.requirement

        enrollment.step_completions.find_or_create_by!(campaign_step: step)
        step_done = step

        if enrollment.current_step.nil?
          enrollment.update!(status: :completed, completed_at: Time.current)
          campaign_done = true
        end
      end

      # Notifications and rewards outside the lock; the completed-status
      # transition above happens at most once, so these can't double-fire.
      if campaign_done
        reward!(enrollment)
      elsif step_done
        Notices.campaign_step(enrollment, step_done, next_step: enrollment.current_step)
      end

      nil
    rescue StandardError => error
      Rails.error.report(error, handled: true)
      nil
    end

    # Gems and the badge land immediately; the merch waits as a claim on the
    # region page. `grant!`'s dedup index is the idempotency anchor: a nil
    # entry means this campaign already paid out, so nothing else is granted.
    def self.reward!(enrollment)
      campaign = enrollment.campaign
      user = enrollment.user

      extra = Notices.standing_change(user) do
        entry = LedgerEntry.grant!(user: user, kind: :campaign_completed,
                                   source: campaign, coins: 0, gems: campaign.gem_reward)
        next if entry.nil?

        user.badges.find_or_create_by!(key: campaign.badge_key)
      end

      Notices.campaign_complete(enrollment, extra: extra)
    end
  end
end
