# frozen_string_literal: true

class FollowsController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, with: -> { head :too_many_requests }

  def create
    followable = find_followable
    follow = current_user.follows.new(followable: followable)

    if follow.save
      redirect_back fallback_location: overview_path
    else
      redirect_back fallback_location: overview_path,
                    alert: follow.errors.full_messages.to_sentence
    end
  rescue ActiveRecord::RecordNotUnique
    redirect_back fallback_location: overview_path
  end

  def destroy
    current_user.follows.find(params[:id]).destroy!
    redirect_back fallback_location: overview_path
  end

  private

  # 404 for a bad type or a hidden target: whether either exists is not this
  # requester's business (same posture as ProfileCommentsController).
  def find_followable
    case params[:followable_type]
    when "User"
      user = User.find_by(id: params[:followable_id])
      raise ActionController::RoutingError, "Not Found" unless user&.profile_visible?

      user
    when "Project"
      project = Project.find_by(id: params[:followable_id])
      raise ActionController::RoutingError, "Not Found" unless project&.publicly_viewable?

      project
    else
      raise ActionController::RoutingError, "Not Found"
    end
  end
end
