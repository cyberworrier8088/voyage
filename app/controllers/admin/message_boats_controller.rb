# frozen_string_literal: true

module Admin
  class MessageBoatsController < BaseController
    def index
      reports = MessageBoatReport.group(:message_boat_id).select("message_boat_id, COUNT(*) AS reports_count")
      @boats = paginate(MessageBoat.joins("LEFT JOIN (#{reports.to_sql}) reported ON reported.message_boat_id = message_boats.id")
                                   .select("message_boats.*, COALESCE(reported.reports_count, 0) AS reports_count")
                                   .includes(:user, :removed_by)
                                   .order(Arel.sql("message_boats.removed_at IS NOT NULL, reports_count DESC, message_boats.id DESC")),
                        per: 50)
    end

    def destroy
      boat = MessageBoat.find(params[:id])
      return redirect_to admin_message_boats_path, status: :see_other, alert: "That boat is already off the map." unless boat.afloat?

      boat.remove!(by: current_user)
      AdminAction.record(actor: current_user, target: boat, action: "message_boat.removed", changes: { body: boat.body })
      redirect_to admin_message_boats_path, status: :see_other, notice: "Boat removed."
    end
  end
end
