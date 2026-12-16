# frozen_string_literal: true

class FollowsController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, name: "minute", by: -> { current_user.id }, with: -> { throttled_form }
  throttle to: 100, within: 1.hour, only: :create, name: "hour", by: -> { current_user.id }, with: -> { throttled_form }

  def create
    followable = find_followable
    current_user.follow!(followable)
    replace_or_back followable
  rescue ActiveRecord::RecordInvalid => e
    redirect_back fallback_location: overview_path, alert: e.record.errors.full_messages.to_sentence
  rescue ActiveRecord::RecordNotUnique
    replace_or_back followable
  end

  def destroy
    follow = current_user.follows.find(params[:id])
    follow.destroy!
    return redirect_back(fallback_location: overview_path) if follow.followable.nil?

    replace_or_back follow.followable
  end

  private

  # A redirect would reload the feed from its first page and drop everything scrolled in below it.
  def replace_or_back(followable)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace_all(".#{FollowButtonComponent.target(followable)}",
                                                      FollowButtonComponent.new(viewer: current_user, followable: followable))
      end
      format.html { redirect_back fallback_location: overview_path }
    end
  end

  # 404 for a bad type or a hidden target: whether either exists is not this requester's business.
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
