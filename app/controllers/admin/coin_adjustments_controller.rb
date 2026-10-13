# frozen_string_literal: true

module Admin
  class CoinAdjustmentsController < BaseController
    before_action :require_super_admin!

    def create
      user = User.find(params[:user_id])
      permitted = params.expect(adjustment: [ :coins, :reason ])
      before = user.coins

      entry = LedgerEntry.grant!(user: user, kind: :granted, actor: current_user,
                                 coins: permitted[:coins], reason: permitted[:reason].to_s.strip)
      if entry.nil?
        return redirect_to admin_user_path(user),
                           alert: "Another adjustment was saved at the same moment. Check the balance and try again."
      end

      AdminAction.record(actor: current_user, target: user, action: "user.coins_adjusted",
                         changes: { "coins" => { "from" => before, "to" => before + entry.coins } })

      redirect_to admin_user_path(user), notice: "#{'%+d' % entry.coins} coins. Balance is now #{user.coins}."
    rescue ActiveRecord::RecordInvalid => e
      redirect_to admin_user_path(user), alert: e.record.errors.full_messages.to_sentence
    end
  end
end
