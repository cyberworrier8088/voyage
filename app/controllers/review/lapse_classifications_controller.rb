# frozen_string_literal: true

module Review
  class LapseClassificationsController < BaseController
    def create
      @project = review_project
      @kind = params[:kind].to_s
      return head :unprocessable_entity unless LapseClassification.kind_names.include?(@kind)

      @timelapses = Lapse::ProjectTimelapses.call(@project).timelapses
      @timelapse = @timelapses.find { |t| t.id == params[:lapse_id].to_s }
      # The whole page when the timelapse is gone, so the Lapses tab loads again and says why.
      return redirect_to lapses_tab if @timelapse.nil?

      respond_to do |format|
        format.turbo_stream do
          # Loading the page renews the reviewer's claim, so a tag without a page load has to as well.
          @project.claim!(current_user) if @project.can_claim?(current_user)
          hours_before = hour_figures
          record
          # The decision form is only replaced when its hours moved, so anything typed into it survives other tags.
          @hours_changed = hour_figures != hours_before
          @untagged = untagged_count
        end
        format.html do
          record
          redirect_to lapses_tab
        end
      end
    end

    private

    def lapses_tab = review_project_path(@project, review_queue_params.merge(pane: "lapses"))

    def record
      @classification = LapseClassification.record!(project: @project, timelapse: @timelapse, kind: @kind, by: current_user)
    end

    # Loads the project again each time: it keeps the ship snapshot it read before the tag changed.
    def hour_figures
      @project = review_project
      @project.current_ship_snapshot&.fetch_missing_art_figures!
      LapseClassification.refresh_durations!(@project, @timelapses)
      @decision = ReviewDecision.new(project: @project, reviewer: current_user)
      review = @decision.hour_review
      [ review.computed_seconds, review.max_approvable_seconds, review.tracked_seconds ]
    end

    def untagged_count
      window = @project.current_ship_snapshot&.window
      tagged = LapseClassification.where(project: @project, lapse_id: @timelapses.map(&:id)).pluck(:lapse_id)
      @timelapses.count { |t| window&.cover?(t.created_at) && tagged.exclude?(t.id) }
    end
  end
end
