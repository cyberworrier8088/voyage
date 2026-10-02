# frozen_string_literal: true

class DevlogCommentsController < ApplicationController
  include PublicDevlogs

  throttle to: 10, within: 1.minute, only: :create, with: -> { head :too_many_requests }

  before_action :set_devlog

  def create
    comment = @devlog.devlog_comments.new(author: current_user, body: params[:body])

    return back_to_devlog alert: comment.errors.full_messages.to_sentence unless comment.save

    Notification.record!(
      user: @devlog.user, actor: current_user, kind: :comment, subject: comment,
      title: "#{current_user.display_name} commented on your devlog for #{@devlog.project.title}",
      body: comment.body.truncate(140),
      path: devlog_page(helpers.dom_id(comment))
    )
    replace_or_back :thread, helpers.dom_id(comment)
  end

  def destroy
    comment = @devlog.devlog_comments.find(params[:id])
    # 404 rather than 403: whether a note exists isn't worth confirming to somebody removing it without cause.
    raise ActionController::RoutingError, "Not Found" unless comment.removable_by?(current_user)

    comment.destroy!
    replace_or_back :thread
  end
end
