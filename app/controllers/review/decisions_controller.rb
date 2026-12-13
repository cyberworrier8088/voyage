# frozen_string_literal: true

module Review
  class DecisionsController < BaseController
    def create
      project = review_project
      @decision = ReviewDecision.new(
        project: project, reviewer: current_user, **decision_params
      )

      ids = queue_ids if params[:open_next] == "1"
      if @decision.save
        project.release_claim!
        redirect_after(project, notice_for(@decision), ids)
      else
        flash.now[:alert] = @decision.errors.full_messages.to_sentence
        @project = project
        @events = project.events.where(kind: Ui::TimelineComponent::KEPT_KINDS).includes(:actor)
        @active_kind = @decision.approving? ? "approve" : "reject"
        render "review/projects/show", status: :unprocessable_content
      end
    end

    private

    def decision_params
      params.expect(review_decision: [ :verdict, :message, :justification,
                                       :approved_hours, :ai_reduced,
                                       :hours_justification, :alternate_tracking, :technical_features,
                                       :high_quality, :hardware_override,
                                       { hardware_checks: {}, hardware_not_applicable: {},
                                         hardware_components: [] } ])
            .to_h.symbolize_keys
    end

    def redirect_after(project, notice, ids)
      return redirect_to review_project_path(project, review_queue_params), notice: notice unless ids

      upcoming = next_in_queue(after: project, ids: ids)
      if upcoming
        redirect_to review_project_path(upcoming, review_queue_params), notice: notice
      else
        redirect_to review_root_path(review_queue_params), notice: "#{notice} Nothing else is waiting."
      end
    end

    def notice_for(decision)
      if decision.approving?
        "Approved."
      else
        "Rejected."
      end
    end
  end
end
