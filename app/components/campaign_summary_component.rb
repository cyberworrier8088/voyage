# frozen_string_literal: true

# The home page's line about campaigns: the viewer's active campaign and
# where they are in it, a waiting reward, or the open regions to pick from.
# A way in that doesn't depend on spotting a lit region on the map, which is
# small on a phone.
class CampaignSummaryComponent < Ui::BaseComponent
  def initialize(user:, **options)
    @user = user
    @options = options
  end

  def render? = enrollment.present? || campaigns.any?

  private

  attr_reader :user

  # The enrollment worth talking about: a reward to claim first, else the
  # campaign in progress.
  def enrollment
    return @enrollment if defined?(@enrollment)

    enrollments = user.campaign_enrollments.includes(campaign: :steps)
    @enrollment = enrollments.completed.detect(&:reward_pending?) ||
                  enrollments.active.detect { |e| e.campaign.published? }
  end

  def campaign = enrollment.campaign

  def campaigns = @campaigns ||= Campaign.published.order(:region_id).to_a

  def step_number
    steps = campaign.steps.to_a
    current = enrollment.current_step
    current ? steps.index(current) + 1 : steps.length
  end

  def wrapper_attrs = merge_attrs("campaign-summary", @options)
end
