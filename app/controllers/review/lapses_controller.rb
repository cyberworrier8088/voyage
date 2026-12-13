# frozen_string_literal: true

module Review
  class LapsesController < BaseController
    def show
      @project = Project.not_draft.includes(:user, :hackatime_links).find(params[:project_id])
      @result = Lapse::ProjectTimelapses.call(@project)
      ids = @result.timelapses.map(&:id)
      @attached = DevlogTimelapse.where(lapse_id: ids).includes(:devlog).index_by(&:lapse_id)
      @classifications = LapseClassification.includes(:project, :classified_by).where(project: @project, lapse_id: ids).index_by(&:lapse_id)
      @window = @project.current_ship_snapshot&.window
      refresh_durations
      render layout: false
    end

    private

    # A timelapse tagged while Lapse was still processing it has no length yet.
    def refresh_durations
      @result.timelapses.each do |timelapse|
        classification = @classifications[timelapse.id]
        next if classification.nil? || classification.duration_seconds == timelapse.duration.to_i

        classification.update!(duration_seconds: timelapse.duration.to_i, recorded_at: timelapse.created_at)
      end
    end
  end
end
