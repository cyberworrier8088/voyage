# frozen_string_literal: true

module Review
  class EarningsController < BaseController
    def show
      mine = ReviewPayout.where(reviewer: current_user)
      @owed = mine.payable.sum(:cents)
      @held = mine.held.sum(:cents)
      @paid = mine.where.not(paid_at: nil).live.sum(:cents)
      @payouts = paginate(mine.newest_first.includes(:project))
    end
  end
end
