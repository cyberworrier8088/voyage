# frozen_string_literal: true

class CampaignPanelComponent < Ui::BaseComponent
  include CampaignStepStates

  def initialize(campaign:, enrollment:, active_enrollment:, crowds:)
    @campaign = campaign
    @enrollment = enrollment
    @active_enrollment = active_enrollment
    @crowds = crowds
  end

  private

  attr_reader :campaign, :enrollment, :active_enrollment, :crowds

  def steps = @steps ||= campaign.steps.to_a

  def route = @route ||= campaign.route_for(enrollment)

  def finishers = crowds.finished(campaign)

  def choosers = crowds.at_fork(campaign)

  def users_on(step) = crowds.on_step(step)

  def walkers
    @walkers ||= campaign.enrollments.active.includes(user: { avatar_attachment: :blob })
                         .order(updated_at: :desc).limit(5).map(&:user)
  end

  def walker_count = @walker_count ||= campaign.enrollments.active.count

  def elsewhere
    active_enrollment if active_enrollment && active_enrollment.campaign_id != campaign.id
  end

  def switch_confirmation
    return nil unless elsewhere

    "Switching campaigns will save your progress. You can change your active campaign at any time."
  end

  def bonus_summary
    parts = []
    parts << pluralize(campaign.gem_reward, "gem") if campaign.gem_reward.positive?
    parts << "the #{campaign.badge_name} badge" if campaign.badge_name.present?
    parts.to_sentence
  end

  def reward_label
    return "Your reward is ready!" if enrollment&.reward_pending?
    return "Earned" if enrollment&.completed?

    "Finish to earn"
  end

  def title_shown
    !campaign.title.to_s.strip.casecmp?(campaign.region_name)
  end

  def status_badge
    return [ "Completed", :green ] if enrollment&.completed?
    return [ "Choose a path", :grape ] if at_fork?
    return [ "Active", :gold ] if enrollment&.active?
    return [ "Paused", :neutral ] if enrollment&.parked?

    nil
  end

  def at_fork? = enrollment&.active? && enrollment.at_fork?


  def mark(step, state)
    return render(Ui::IconComponent.new(:chest)) if step.prize?
    return "✓" if state == :done

    actions = (route.include?(step) ? route : campaign.route(step.path)).reject(&:prize?)
    actions.index(step).to_i + 1
  end

  def step_detail(step, state)
    count = if counted?(step)
      state == :ahead ? "#{step.requirement} needed" : "#{progress_on(step)} of #{step.requirement}"
    end
    size = "#{step.min_members}+ people" if step.circuit_streak?
    [ kind_hint(step), size, count ].compact.join(" · ")
  end

  def rewards(step)
    return [] if step.prize?

    list = []
    list << [ "+#{step.coins} coins", :gold ] if step.coins.positive?
    list << [ "+#{pluralize(step.gems, 'gem')}", :grape ] if step.gems.positive?
    step.prize_names.each { |name| list << [ name, :sky ] }
    list
  end

  def pending_prizes
    return [] unless enrollment

    @pending_prizes ||= enrollment.step_completions.includes(campaign_step: :prize_item)
                                  .order(:created_at).select(&:prize_pending?)
  end
end
