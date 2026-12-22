# frozen_string_literal: true

module Admin
  class StaffMessagesController < BaseController
    def index
      @replies = paginate(StaffMessage.replies.includes(:user).newest_first, per: 50)
      @unread_ids = @replies.reject(&:read?).map(&:id).to_set
      StaffMessage.where(id: @unread_ids).update_all(read_at: Time.current) if @unread_ids.any?
    end

    def respond
      reply = StaffMessage.replies.includes(:user).find(params[:id])
      text = params[:message].to_s.strip
      return redirect_to admin_staff_messages_path, alert: "Write a message first." if text.empty?
      return redirect_to admin_staff_messages_path, alert: "Keep it under #{StaffMessage::MAX_LENGTH} characters." if text.length > StaffMessage::MAX_LENGTH

      Notices.staff_message(reply.user, text: text, from: current_user)
      AdminAction.record(actor: current_user, target: reply.user, action: "user.messaged", changes: { "message" => text })
      redirect_to admin_staff_messages_path, notice: "Response sent to #{reply.user.display_name}."
    end
  end
end
