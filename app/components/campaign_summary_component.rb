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

    enrollments = user.campaign_enrollments.includes(:path, campaign: [ :steps, :paths ])
    @enrollment = enrollments.completed.detect(&:reward_pending?) ||
                  enrollments.active.detect { |e| e.campaign.published? }
  end

  def campaign = enrollment.campaign

  def campaigns = @campaigns ||= Campaign.published.order(:region_id).to_a

  def steps = @steps ||= campaign.route_for(enrollment)

  def current_step = defined?(@current_step) ? @current_step : (@current_step = enrollment.current_step)

  def at_fork? = enrollment.active? && enrollment.at_fork?

  def step_number = current_step ? steps.index(current_step) + 1 : done_count

  def done_count
    return steps.index(current_step) if current_step
    return campaign.steps_before_fork.size if at_fork?

    steps.length
  end

  def wrapper_attrs = merge_attrs("campaign-summary home-row", @options)
end
