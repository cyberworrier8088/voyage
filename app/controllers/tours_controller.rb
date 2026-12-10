# frozen_string_literal: true

class ToursController < ApplicationController
  def create
    key = (params[:key].presence || "walkthrough").to_sym
    column = Ui::TourComponent::SEEN_COLUMNS[key]
    return head :bad_request if column.nil?

    key == :walkthrough ? finish_walkthrough! : mark(column)

    head :no_content
  end

  private

  def mark(column)
    return if current_user.public_send(column).present?

    current_user.update!(column => Time.current)
  end
end
