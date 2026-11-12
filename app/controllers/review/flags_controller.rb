# frozen_string_literal: true

module Review
  class FlagsController < BaseController
    before_action :set_project
    before_action :require_admin!, only: :destroy

    def create
      if @project.flag!(actor: current_user, body: body)
        User.admins.in_good_standing.find_each do |admin|
          Notification.record!(user: admin, actor: current_user, kind: :review, subject: @project, body: body,
                               title: "#{current_user.display_name} flagged #{@project.title} for an admin",
                               path: review_project_path(@project))
        end
        redirect_to review_project_path(@project),
                    notice: "Flagged for admin."
      else
        redirect_to review_project_path(@project), alert: "A flag needs a reason."
      end
    end

    # Admin-only: otherwise the overruled reviewer could put it right back.
    def destroy
      flagger = @project.events.where(kind: :flagged).order(:created_at).last&.actor
      if @project.unflag!(actor: current_user, body: body)
        Notification.record!(user: flagger, actor: current_user, kind: :review, subject: @project, body: body,
                             title: "#{current_user.display_name} cleared your flag on #{@project.title}",
                             path: review_project_path(@project))
      end
      redirect_to review_project_path(@project), notice: "Back in the standard queue."
    end

    private

    def set_project = @project = review_project

    def body = params.dig(:project_event, :body)
  end
end
