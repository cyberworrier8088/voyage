# frozen_string_literal: true

module CampaignStepStates
  def state_of(step)
    return :done if done_ids.include?(step.id)
    return :current if current_step&.id == step.id

    :ahead
  end

  def current_step
    return nil unless enrollment && !enrollment.completed?

    @current_step ||= steps.find { |step| done_ids.exclude?(step.id) }
  end

  def done_ids
    @done_ids ||= enrollment ? enrollment.step_completions.pluck(:campaign_step_id).to_set : Set.new
  end

  def progress_on(step) = enrollment ? enrollment.progress_on(step) : 0

  def counted?(step) = step.requirement > 1

  def kind_hint(step)
    step.kind_label unless step.kind_label.casecmp?(step.descriptor.strip)
  end
end
