# frozen_string_literal: true

module Review
  class LapseClassificationsController < BaseController
    def create
      project = review_project
      kind = params[:kind].to_s
      return head :unprocessable_entity unless LapseClassification.kind_names.include?(kind)

      timelapse = Lapse::ProjectTimelapses.call(project).timelapses.find { |t| t.id == params[:lapse_id].to_s }
      LapseClassification.record!(project: project, timelapse: timelapse, kind: kind, by: current_user) if timelapse
      # The whole page, since the tag changes the hours in the decision form.
      redirect_to review_project_path(project, pane: "lapses")
    end
  end
end
