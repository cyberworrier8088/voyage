# frozen_string_literal: true

module Admin
  class SlackDropsController < BaseController
    STATUSES = { "" => "All", "claimed" => "Claimed", "unclaimed" => "Unclaimed" }.freeze

    def index
      drops = SlackDrop.newest_first.includes(:claimed_by)
      drops = drops.where.not(claimed_at: nil) if params[:status] == "claimed"
      drops = drops.where(claimed_at: nil) if params[:status] == "unclaimed"
      @drops = paginate(drops, per: 50)

      @total = SlackDrop.count
      @claimed = SlackDrop.where.not(claimed_at: nil).count
      @coins_paid = LedgerEntry.slack_drop.sum(:coins)
      @active_huddles = SlackHuddle.active.order(:next_drop_at)
      @setting = Setting.current
      @disabled_users = paginate(User.where.not(slack_drops_disabled_at: nil).order(slack_drops_disabled_at: :desc),
                                 param: :disabled_page, per: 25)
    end
  end
end
