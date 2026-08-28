# frozen_string_literal: true

# Profile pages are public to read, but commenting requires sign-in.
class ProfileCommentsController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, with: -> { head :too_many_requests }

  before_action :set_page, only: :create

  def create
    comment = @page.profile_comments.new(author: current_user, body: params[:body])

    unless comment.save
      return redirect_to profile_path(@page.username),
                         alert: comment.errors.full_messages.to_sentence
    end

    redirect_to profile_path(@page.username, anchor: "comments")
  end

  def destroy
    comment = ProfileComment.find(params[:id])
    # 404 rather than 403: whether a note exists is not worth confirming to
    # somebody who has no business removing it.
    raise ActionController::RoutingError, "Not Found" unless comment.removable_by?(current_user)

    name = comment.user.username
    comment.destroy!
    redirect_to profile_path(name, anchor: "comments")
  end

  private

  # 404, not 403, for the same reason as above: don't leak which usernames exist.
  def set_page
    @page = User.find_by(username: Usernames.normalize(params[:username]))
    raise ActionController::RoutingError, "Not Found" unless @page&.profile_visible?
  end
end
