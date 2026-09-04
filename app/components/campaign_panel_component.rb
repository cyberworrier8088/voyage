# frozen_string_literal: true

# The region page's campaign panel: description, the start/resume call to
# action or the viewer's current step, the step list, and the merch claim
# once beaten. The same steps are also drawn as trail nodes on the map
# (CampaignTrailComponent); the list is the version that works without
# hunting for nodes on a small map.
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

  # The active enrollment that would be parked by starting this one.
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
    return [ "Completed", :verdant ] if enrollment&.completed?
    return [ "Active", :brass ] if enrollment&.active?
    return [ "Parked", :neutral ] if enrollment&.parked?

    nil
  end

  STATE_MARKS = { done: "✓", current: "›", ahead: "·" }.freeze

  def state_mark(state) = STATE_MARKS.fetch(state)
end
