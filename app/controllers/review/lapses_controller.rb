# frozen_string_literal: true

module Review
  class LapsesController < BaseController
    def show
      @project = Project.not_draft.includes(:user, :hackatime_links).find(params[:project_id])
      @result = Lapse::ProjectTimelapses.call(@project)
      @attached = DevlogTimelapse.where(lapse_id: @result.timelapses.map(&:id)).includes(:devlog)
                                 .index_by(&:lapse_id)
      render layout: false
    end
  end
end
