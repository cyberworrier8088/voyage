# frozen_string_literal: true

module Review
  # Approve and reject share this one action/form; ReviewDecision handles the
  # verdict-specific requirements and validation.
  class DecisionsController < BaseController
    def create
      project = review_project
      @decision = ReviewDecision.new(
        project: project, reviewer: current_user, **decision_params
      )

      if @decision.save
        redirect_to review_project_path(project), notice: notice_for(@decision)
      else
        # Error goes in the flash, not inline: the hours field can be hidden
        # by the dropdown pane, so an inline error there could go unseen.
        flash.now[:alert] = @decision.errors.full_messages.to_sentence
        @project = project
        @events = project.events.includes(:actor)
        @active_kind = @decision.approving? ? "approve" : "reject"
        render "review/projects/show", status: :unprocessable_content
      end
    end

    private

    def decision_params
      params.expect(review_decision: [ :verdict, :message, :justification,
                                       :approved_hours, :ai_reduced,
                                       :hours_justification, :high_quality, :hardware_override,
                                       { hardware_checks: {}, hardware_not_applicable: {} } ])
            .to_h.symbolize_keys
    end

    def notice_for(decision)
      if decision.approving?
        "Approved. The participant can read your note."
      else
        "Rejected, with your reason attached."
      end
    end
  end
end
