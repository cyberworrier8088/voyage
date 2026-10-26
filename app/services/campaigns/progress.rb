# frozen_string_literal: true

module Campaigns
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
          break
        end

        next if enrollment.progress_on(step) < step.requirement

        enrollment.step_completions.find_or_create_by!(campaign_step: step)
        step_done = step

        if enrollment.current_step.nil? && !enrollment.at_fork?
          enrollment.update!(status: :completed, completed_at: Time.current)
          campaign_done = true
        end
      end

      return nil if step_done.nil?

      extra = reward_step!(enrollment, step_done)
      if campaign_done
        reward!(enrollment, extra: extra)
      else
        Notices.campaign_step(enrollment, step_done, next_step: enrollment.current_step,
                                                     fork: enrollment.at_fork?, extra: extra)
      end

      nil
    rescue StandardError => error
      Rails.error.report(error, handled: true)
      nil
    end

    # Coins and gems go through `grant!`, whose dedup index keeps a step from paying twice; the unlock row is unique too.
    def self.reward_step!(enrollment, step)
      return [] unless step.rewarding?

      user = enrollment.user
      Notices.standing_change(user) do
        if step.coins.positive? || step.gems.positive?
          LedgerEntry.grant!(user: user, kind: :campaign_step_completed, source: step,
                             coins: step.coins, gems: step.gems)
        end
        if (prize = step.prize_entry)
          user.unlocks.find_or_create_by!(kind: prize.kind, key: prize.key) { |unlock| unlock.source = step }
        end
      end
    end

    # `grant!`'s dedup index is the idempotency anchor: a nil entry means this campaign already paid out.
    def self.reward!(enrollment, extra: [])
      campaign = enrollment.campaign
      user = enrollment.user

      extra += Notices.standing_change(user) do
        entry = LedgerEntry.grant!(user: user, kind: :campaign_completed,
                                   source: campaign, coins: 0, gems: campaign.gem_reward)
        next if entry.nil?

        user.badges.find_or_create_by!(key: campaign.badge_key)
        if Stickers.find(campaign.reward_sticker)
          user.sticker_grants.create_or_find_by!(key: campaign.reward_sticker) { it.source = campaign }
        end
      end

      Notices.campaign_complete(enrollment, extra: extra)
    end
  end
end
