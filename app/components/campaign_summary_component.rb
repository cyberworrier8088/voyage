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

  def steps = @steps ||= campaign.steps.to_a

  def current_step = defined?(@current_step) ? @current_step : (@current_step = enrollment.current_step)

  def step_number = current_step ? steps.index(current_step) + 1 : steps.length

  def done_count = current_step ? steps.index(current_step) : steps.length

  def wrapper_attrs = merge_attrs("campaign-summary home-row", @options)
end
