# frozen_string_literal: true

module Review
  # Approving and rejecting. One action for both, because they are one form with
  # one submit path and differ only in what they are required to say, and that
  # difference belongs to ReviewDecision, which can report it back attached to
  # the field that is missing.
  class DecisionsController < BaseController
    def create
      project = Project.where.not(status: :draft).find(params[:project_id])
      @decision = ReviewDecision.new(
        project: project, reviewer: current_user, **decision_params
      )

      if @decision.save
        redirect_to review_project_path(project), notice: notice_for(@decision)
      else
        # Straight back to the panel with the half-written text still in the
        # boxes. The reason goes in the flash: the hours box lives inside a
        # pane the dropdown can hide, and an error nobody can see is worse
        # than no error at all.
        flash.now[:alert] = @decision.errors.full_messages.to_sentence
        @project = project
        @events = project.events.includes(:actor)
        # Back on the verdict they were writing, not on the comment box.
        @active_kind = @decision.approving? ? "approve" : "reject"
        render "review/projects/show", status: :unprocessable_content
      end
    end

    private

    def decision_params
      params.expect(review_decision: [ :verdict, :message, :justification,
                                       :approved_hours, :ai_reduced,
                                       :hours_justification ]).to_h.symbolize_keys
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
