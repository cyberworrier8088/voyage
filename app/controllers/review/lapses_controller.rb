# frozen_string_literal: true

module Review
  class LapsesController < BaseController
    def show
      @project = Project.not_draft.includes(:user, :hackatime_links).find(params[:project_id])
      @result = Lapse::ProjectTimelapses.call(@project)
      LapseClassification.refresh_durations!(@project, @result.timelapses)
      ids = @result.timelapses.map(&:id)
      @attached = DevlogTimelapse.where(lapse_id: ids).includes(:devlog).index_by(&:lapse_id)
      @classifications = LapseClassification.includes(:project, :classified_by).where(project: @project, lapse_id: ids).index_by(&:lapse_id)
      @window = @project.current_ship_snapshot&.window
      render layout: false
    end
  end
end
