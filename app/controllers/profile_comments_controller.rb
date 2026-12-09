# frozen_string_literal: true

class ProfileCommentsController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, name: "minute", by: -> { current_user.id }, with: -> { throttled_form }
  throttle to: 60, within: 1.hour, only: :create, name: "hour", by: -> { current_user.id }, with: -> { throttled_form }

  before_action :set_page, only: :create

  def create
    comment = @page.profile_comments.new(author: current_user, body: params[:body])

    return reject_form(comment.errors.full_messages.to_sentence, profile_path(@page.username)) unless comment.save

    unless Mentions.users_in(comment.body).exists?(id: @page.id)
      Notification.record!(
        user: @page, actor: current_user, kind: :comment, subject: comment,
        title: "#{current_user.display_name} commented on your profile",
        body: comment.body.truncate(140),
        path: profile_path(@page.username, anchor: helpers.dom_id(comment))
      )
    end
    redirect_to profile_path(@page.username, anchor: "comments")
  end

  def destroy
    comment = ProfileComment.find(params[:id])
    # 404 rather than 403: whether a note exists isn't worth confirming to somebody removing it without cause.
    raise ActionController::RoutingError, "Not Found" unless comment.removable_by?(current_user)

    name = comment.user.username
    comment.destroy!
    redirect_to profile_path(name, anchor: "comments")
  end

  private

  def set_page
    @page = User.find_by(username: Usernames.normalize(params[:username]))
    raise ActionController::RoutingError, "Not Found" unless @page&.profile_visible?
  end
end
