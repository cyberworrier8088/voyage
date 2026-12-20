# frozen_string_literal: true

class MessageBoatsController < ApplicationController
  before_action { head :not_found unless fairgrounds? }
  before_action :set_boat, only: %i[destroy like unlike report]
  throttle to: 5, within: 1.minute, only: :create, by: -> { current_user.id }, with: -> { throttled_form }
  throttle to: 30, within: 1.minute, only: %i[like unlike], name: "boat-like", by: -> { current_user.id },
           with: -> { head :too_many_requests }
  throttle to: 10, within: 1.hour, only: :report, name: "boat-report", by: -> { current_user.id },
           with: -> { head :too_many_requests }

  def create
    return head :not_found unless silver_shells?

    MessageBoat.launch!(user: current_user, body: params[:body].to_s, area: params[:area])
    redirect_to overview_path, notice: "Your boat is on the water."
  rescue MessageBoat::Refused => refusal
    redirect_to boats_tab_path, alert: refusal.message,
                flash: { boat_body: params[:body].to_s.first(MessageBoat::MAX_LENGTH), boat_area: params[:area].to_s.first(20) }
  end

  def destroy
    return head :forbidden unless @boat.removable_by?(current_user)

    @boat.remove!(by: current_user)
    if current_user != @boat.user
      AdminAction.record(actor: current_user, target: @boat, action: "message_boat.removed", changes: { body: @boat.body })
    end
    return redirect_to boats_tab_path, status: :see_other, notice: "Boat removed." if params[:tab] == "boats"

    redirect_back_or_to overview_path, status: :see_other, notice: "Boat removed."
  end

  def like
    @boat.likes.create!(user: current_user)
    render json: liked(true)
  rescue ActiveRecord::RecordNotUnique
    render json: liked(true)
  rescue ActiveRecord::RecordInvalid
    head :unprocessable_content
  end

  def unlike
    @boat.likes.find_by(user: current_user)&.destroy!
    render json: liked(false)
  end

  def report
    @boat.reports.create_or_find_by!(user: current_user)
    head :no_content
  end

  private

  def set_boat
    @boat = MessageBoat.shown.find_by(id: params[:id]) or head :not_found
  end

  # tabs_controller.js opens the panel that holds the element named in ?show=.
  def boats_tab_path = map_region_path("arcade", show: "arcade-panel-boats")

  def liked(state) = { liked: state, likes: @boat.reload.likes_count }
end
