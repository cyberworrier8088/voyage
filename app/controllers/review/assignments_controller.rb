# frozen_string_literal: true

module Review
  # The set of reviewers and admins tagged on a submission, replaced whole
  # from the picker. Not a claim and not a decision: anyone can still decide
  # it, and anyone can change the set.
  class AssignmentsController < BaseController
    def update
      project = review_project
      reviewers = User.reviewers.where(id: params.fetch(:assignment, {})[:reviewer_ids])
      before = project.assigned_reviewers.to_a

      unless project.retag!(actor: current_user, reviewers: reviewers)
        return redirect_to review_project_path(project), alert: "Only an admin can tag reviewers on a flagged project."
      end
      (project.assigned_reviewers.to_a - before).each do |reviewer|
        Notification.record!(user: reviewer, actor: current_user, kind: :review, subject: project,
                             title: "#{current_user.display_name} tagged you on #{project.title}",
                             path: review_project_path(project))
      end

      redirect_to review_project_path(project), notice: notice_for(before, project.assigned_reviewers.to_a)
    end

    private

    def notice_for(before, after)
      added = (after - before).map(&:display_name)
      removed = (before - after).map(&:display_name)
      return "Tags unchanged." if added.empty? && removed.empty?

      [ ("Tagged #{added.to_sentence}." if added.any?),
        ("Untagged #{removed.to_sentence}." if removed.any?) ].compact.join(" ")
    end
  end
end
