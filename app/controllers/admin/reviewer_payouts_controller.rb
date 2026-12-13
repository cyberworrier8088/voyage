# frozen_string_literal: true

module Admin
  class ReviewerPayoutsController < BaseController
    def index
      payable = ReviewPayout.payable.includes(:reviewer).order(:created_at, :id).to_a
      @owed = payable.group_by(&:reviewer).sort_by { |_, rows| -rows.sum(&:cents) }
      @spot_checks = ReviewPayout.spot_check_pending.live.unpaid.includes(:reviewer, :project).order(:created_at, :id)
      @held_cents = ReviewPayout.held.sum(:cents)
      @paid_cents = ReviewPayout.live.where.not(paid_at: nil).sum(:cents)
    end

    def pay
      reviewer = User.find(params[:reviewer_id])
      rows = ReviewPayout.pay!(reviewer: reviewer, ids: Array(params[:ids]), by: current_user)
      notice = rows.any? ? "Marked #{helpers.number_to_currency(rows.sum(&:cents) / 100.0)} paid to #{reviewer.display_name}." : "Nothing was left to mark paid."
      redirect_to admin_reviewer_payouts_path, notice: notice
    end

    def spot_check
      payout = ReviewPayout.find(params[:id])
      result = params[:result].presence_in(%w[passed failed])
      return redirect_to(admin_reviewer_payouts_path, alert: "Pick pass or fail.") unless result && payout.spot_check_pending?
      return redirect_to(admin_reviewer_payouts_path, alert: "Someone else has to check your own review.") if payout.reviewer_id == current_user.id

      payout.spot_check!(result, by: current_user)
      redirect_to admin_reviewer_payouts_path, notice: "Spot-check #{result}."
    end
  end
end
