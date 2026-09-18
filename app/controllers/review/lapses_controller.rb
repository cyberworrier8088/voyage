# frozen_string_literal: true

module Review
  class LapsesController < BaseController
    def show
      @project = Project.not_draft.includes(:user, :hackatime_links).find(params[:project_id])
      @result = Lapse::ProjectTimelapses.call(@project)
      render layout: false
    end
  end
end
