# frozen_string_literal: true

module CampaignStepStates
  def state_of(step)
    return :done if done_ids.include?(step.id)
    return :current if current_step&.id == step.id
    return :off_path if off_path?(step)

    :ahead
  end

  def current_step
    return nil unless enrollment && !enrollment.completed?

    @current_step ||= enrollment.current_step
  end

  def done_ids
    @done_ids ||= enrollment ? enrollment.step_completions.pluck(:campaign_step_id).to_set : Set.new
  end

  # A step on a path the member didn't take.
  def off_path?(step)
    enrollment&.campaign_path_id.present? && step.campaign_path_id.present? &&
      step.campaign_path_id != enrollment.campaign_path_id
  end

  def progress_on(step)
    return 0 unless enrollment

    (@progress ||= {})[step.id] ||= enrollment.progress_on(step)
  end

  def counted?(step) = step.requirement > 1

  def kind_hint(step)
    step.kind_label unless step.kind_label.casecmp?(step.descriptor.strip)
  end
end
