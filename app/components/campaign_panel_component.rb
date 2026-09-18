# frozen_string_literal: true

class CampaignPanelComponent < Ui::BaseComponent
  include CampaignStepStates

  def initialize(campaign:, enrollment:, active_enrollment:)
    @campaign = campaign
    @enrollment = enrollment
    @active_enrollment = active_enrollment
  end

  private

  attr_reader :campaign, :enrollment, :active_enrollment

  def steps = @steps ||= campaign.steps.to_a

  def walkers = @walkers ||= campaign.enrollments.active.includes(:user).order(updated_at: :desc).limit(5).map(&:user)

  def walker_count = @walker_count ||= campaign.enrollments.active.count

  def elsewhere
    active_enrollment if active_enrollment && active_enrollment.campaign_id != campaign.id
  end

  def switch_confirmation
    return nil unless elsewhere

    "This parks your progress in #{elsewhere.campaign.title}. It's kept, " \
      "and you can switch back any time."
  end

  def reward_summary
    parts = []
    parts << "#{campaign.gem_reward} gems" if campaign.gem_reward.positive?
    parts << "the #{campaign.badge_name} badge" if campaign.badge_name.present?
    parts << campaign.reward_item.name if campaign.reward_item
    parts.to_sentence
  end

  def status_badge
    return [ "Completed", :green ] if enrollment&.completed?
    return [ "Active", :gold ] if enrollment&.active?
    return [ "Parked", :neutral ] if enrollment&.parked?

    nil
  end

  STATE_MARKS = { done: "✓", current: "›", ahead: "·" }.freeze

  def state_mark(state) = STATE_MARKS.fetch(state)
end
