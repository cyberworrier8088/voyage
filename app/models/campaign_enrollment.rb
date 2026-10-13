# frozen_string_literal: true

# A partial unique index guarantees at most one active enrollment per user; parking keeps the progress rows so switching back resumes.
class CampaignEnrollment < ApplicationRecord
  belongs_to :campaign, inverse_of: :enrollments
  belongs_to :user
  belongs_to :reward_order, class_name: "ShopOrder", optional: true

  has_many :step_actions, class_name: "CampaignStepAction", dependent: :destroy,
           inverse_of: :campaign_enrollment
  has_many :step_completions, class_name: "CampaignStepCompletion", dependent: :destroy,
           inverse_of: :campaign_enrollment

  enum :status, { active: 0, parked: 1, completed: 2 }, validate: true

  validates :user_id, uniqueness: { scope: :campaign_id }

  def self.start!(user:, campaign:)
    enrollment = nil

    user.with_lock do
      enrollment = find_or_initialize_by(user: user, campaign: campaign)

      unless campaign.published?
        enrollment.errors.add(:base, "That campaign is not open.")
        break
      end
      unless user.can_earn?
        enrollment.errors.add(:base, "You're over 18, so you can't start a campaign.")
        break
      end
      if enrollment.completed?
        enrollment.errors.add(:base, "You have already beaten this campaign.")
        break
      end
      # A fresh record defaults to active, so persisted? is what separates "already running" from "not started yet".
      break if enrollment.persisted? && enrollment.active?

      user.campaign_enrollments.active.where.not(campaign: campaign)
          .update_all(status: :parked)
      enrollment.status = :active
      enrollment.started_at ||= Time.current
      enrollment.save!
    end

    enrollment
  rescue ActiveRecord::RecordNotUnique
    retry
  end

  # First step without a completion row, derived rather than stored, so an admin reordering steps cannot strand anybody.
  def current_step
    return nil unless campaign

    done_ids = step_completions.pluck(:campaign_step_id)
    campaign.steps.find { |step| done_ids.exclude?(step.id) }
  end

  def done?(step) = step_completions.exists?(campaign_step: step)

  def progress_on(step) = step_actions.where(campaign_step: step).count

  def reward_pending? = completed? && reward_order_id.nil? && reward_declined_at.nil?
end
