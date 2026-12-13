# frozen_string_literal: true

module Review
  class EarningsController < BaseController
    def show
      payable = ReviewPayout.payable.order(:created_at, :id).to_a.group_by(&:reviewer_id)
      held = ReviewPayout.held.group(:reviewer_id).sum(:cents)
      paid = ReviewPayout.live.where.not(paid_at: nil).group(:reviewer_id).sum(:cents)
      reviewers = User.where(id: payable.keys | held.keys | paid.keys).index_by(&:id)

      @reviewers = reviewers.map do |id, reviewer|
        rows = payable.fetch(id, [])
        { reviewer: reviewer, payable: rows, owed: rows.sum(&:cents), held: held.fetch(id, 0), paid: paid.fetch(id, 0) }
      end.sort_by { |row| [ -row[:owed], -row[:held], row[:reviewer].display_name.to_s ] }

      @owed = @reviewers.sum { |row| row[:owed] }
      @held = held.values.sum
      @paid = paid.values.sum
      @spot_checks = ReviewPayout.spot_check_pending.live.unpaid.includes(:reviewer, :project).order(:created_at, :id) if admin?
      @payouts = paginate(ReviewPayout.where(reviewer: current_user).newest_first.includes(:project))
      @reship_payout_ids = reship_payout_ids(@payouts.to_a)
    end

    private

    # A decision made after the project's first reship was a decision on a reship.
    def reship_payout_ids(payouts)
      first_reship = ProjectEvent.reshipped.where(project_id: payouts.map(&:project_id))
                                 .group(:project_id).minimum(:created_at)
      payouts.select { |payout| first_reship[payout.project_id]&.<=(payout.created_at) }.to_set(&:id)
    end
  end
end
