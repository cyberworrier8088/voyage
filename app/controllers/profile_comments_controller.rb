# frozen_string_literal: true

# Notes left on somebody else's page.
#
# The page itself is public; writing on it is not. Everything here is behind
# the ordinary sign-in gate, so a stranger reads and nothing more, and every
# note carries the character name of whoever wrote it.
class ProfileCommentsController < ApplicationController
  # Somebody bored with a script can otherwise fill a page faster than the
  # person it belongs to can clear it.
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

  # The same 404 a name nobody has ever had gets, for the same reason: a page
  # that refuses writes differently from one that does not exist tells a
  # stranger who is in the programme.
  def set_page
    @page = User.find_by(username: Usernames.normalize(params[:username]))
    raise ActionController::RoutingError, "Not Found" unless @page&.profile_visible?
  end
end
