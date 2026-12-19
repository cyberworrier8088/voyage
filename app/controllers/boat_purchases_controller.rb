# frozen_string_literal: true

class BoatPurchasesController < ApplicationController
  before_action { head :not_found unless silver_shells? }
  throttle to: 5, within: 1.minute, only: :create, by: -> { current_user.id }, with: -> { throttled_form }

  def create
    quantity = Integer(params[:quantity].to_s.first(4), 10, exception: false)
    MessageBoat.buy!(user: current_user, quantity: quantity)
    redirect_to booth_path, notice: quantity == 1 ? "You bought a message boat." : "You bought #{quantity} message boats."
  rescue MessageBoat::Refused => refusal
    redirect_to booth_path, alert: refusal.message
  end

  private

  # tabs_controller.js opens the panel that holds the element named in ?show=.
  def booth_path = map_region_path("arcade", show: "arcade-panel-booth")
end
