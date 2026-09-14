# frozen_string_literal: true

class CampaignSummaryComponent < Ui::BaseComponent
  def initialize(user:, **options)
    @user = user
    @options = options
  end

  def render? = enrollment.present? || campaigns.any?

  private

  attr_reader :user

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
