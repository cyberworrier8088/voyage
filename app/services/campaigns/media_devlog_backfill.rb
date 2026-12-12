# frozen_string_literal: true

module Campaigns
  # One-off: counts media devlogs posted while a member was already on a devlog step, before devlogs counted on posting.
  module MediaDevlogBackfill
    def self.call
      counted = 0

      CampaignEnrollment.active.joins(:campaign).merge(Campaign.published).includes(:user).find_each do |enrollment|
        step = enrollment.current_step
        next unless step&.write_devlogs?

        devlogs = enrollment.user.devlogs.joins(:project, :media_attachments).distinct
                            .where(projects: { deleted_at: nil }, created_at: enrollment.step_opened_at(step)..)
                            .order(:created_at, :id)
        devlogs.each do |devlog|
          # A devlog posted while on this step must not count toward the step after it.
          break unless enrollment.current_step == step
          next if enrollment.step_actions.exists?(subject: devlog)

          Progress.record!(user: enrollment.user, kind: :write_devlogs, subject: devlog)
          counted += 1 if enrollment.step_actions.exists?(subject: devlog)
        end
      end

      counted
    end
  end
end
