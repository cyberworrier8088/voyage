# frozen_string_literal: true

# A partial unique index guarantees at most one active enrollment per user; parking keeps the progress rows so switching back resumes.
class CampaignEnrollment < ApplicationRecord
  belongs_to :campaign, inverse_of: :enrollments
  belongs_to :user
  belongs_to :reward_order, class_name: "ShopOrder", optional: true
  belongs_to :path, class_name: "CampaignPath", foreign_key: :campaign_path_id, optional: true,
             inverse_of: :enrollments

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

  def route = campaign ? campaign.route_for(self) : []

  # First route step without a completion row, derived rather than stored, so an admin reordering steps cannot strand anybody.
  # Nil while the member stands at the fork, since no path's steps are theirs yet. Prize steps are never current.
  def current_step
    return nil if at_fork?

    done_ids = step_completions.pluck(:campaign_step_id)
    route.find { |step| !step.prize? && done_ids.exclude?(step.id) }
  end

  def at_fork?
    return false if campaign.nil? || path.present? || !campaign.forked?

    done_ids = step_completions.pluck(:campaign_step_id)
    campaign.steps_before_fork.all? { |step| step.prize? || done_ids.include?(step.id) }
  end

  # A path is fixed once a step on it is done; before that the member can still change their mind.
  def path_locked?
    path.present? && step_completions.where(campaign_step_id: campaign.steps_on(path).map(&:id)).exists?
  end

  def choose_path!(new_path)
    with_lock do
      if new_path.campaign_id != campaign_id
        errors.add(:base, "That path belongs to a different campaign.")
      elsif completed?
        errors.add(:base, "You have already beaten this campaign.")
      elsif path_locked? && path != new_path
        errors.add(:base, "You've finished a step on #{path.name}, so you can't switch paths.")
      else
        update!(path: new_path)
      end
    end
    errors.none?
  end

  def done?(step) = step_completions.exists?(campaign_step: step)

  def progress_on(step) = step_actions.where(campaign_step: step).count

  def reward_pending? = completed? && reward_order_id.nil? && reward_declined_at.nil?
end
