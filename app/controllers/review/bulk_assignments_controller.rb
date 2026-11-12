# frozen_string_literal: true

module Review
  # Adds one reviewer to the tags on several queued submissions; existing tags stay.
  class BulkAssignmentsController < BaseController
    LIMIT = 100

    def create
      reviewer = User.reviewers.find_by(id: params[:reviewer_id])
      ids = Array(params[:project_ids]).compact_blank.uniq.first(LIMIT)
      back = review_root_path(review_queue_params)
      return redirect_to back, alert: "Pick a reviewer." unless reviewer&.can_review?
      return redirect_to back, alert: "Tick at least one submission." if ids.empty?

      tagged = Project.awaiting_review.where(id: ids).includes(:assigned_reviewers).select do |project|
        next false if project.assigned_reviewers.include?(reviewer)

        project.retag!(actor: current_user, reviewers: project.assigned_reviewers.to_a + [ reviewer ])
        true
      end

      if tagged.any?
        Notification.record!(user: reviewer, actor: current_user, kind: :review, subject: tagged.first,
                             title: "#{current_user.display_name} tagged you on " \
                                    "#{tagged.one? ? tagged.first.title : "#{tagged.size} submissions"}",
                             path: tagged.one? ? review_project_path(tagged.first) : review_root_path(list: "tagged"))
      end
      redirect_to back, notice: "Tagged #{reviewer.display_name} on #{tagged.size} #{'submission'.pluralize(tagged.size)}."
    end
  end
end
