# frozen_string_literal: true

module Admin
  class ReviewerPayoutsController < BaseController
    def pay
      reviewer = User.find(params[:reviewer_id])
      rows = ReviewPayout.pay!(reviewer: reviewer, ids: Array(params[:ids]), by: current_user)
      notice = rows.any? ? "Marked #{helpers.number_to_currency(rows.sum(&:cents) / 100.0)} paid to #{reviewer.display_name}." : "Nothing was left to mark paid."
      redirect_to review_earnings_path, notice: notice
    end

    def spot_check
      payout = ReviewPayout.find(params[:id])
      result = params[:result].presence_in(%w[passed failed])
      return redirect_to(review_earnings_path, alert: "Pick pass or fail.") unless result && payout.spot_check_pending?
      return redirect_to(review_earnings_path, alert: "Someone else has to check your own review.") if payout.reviewer_id == current_user.id

      payout.spot_check!(result, by: current_user)
      redirect_to review_earnings_path, notice: "Spot-check #{result}."
    end
  end
end
