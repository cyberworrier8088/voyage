# frozen_string_literal: true

module Admin
  class StaffMessagesController < BaseController
    SHOWN_PER_MEMBER = 5

    # One entry per member, ordered by their latest reply, so a new reply moves that member to the top.
    def index
      summaries = StaffMessage.replies.group(:user_id)
                              .select(:user_id, "MAX(created_at) AS latest_at", "COUNT(*) AS replies_count",
                                      "COUNT(*) FILTER (WHERE read_at IS NULL) AS unread_count")
                              .order(Arel.sql("MAX(created_at) DESC"))
      @summaries = paginate(summaries, per: 25)
      member_ids = @summaries.map(&:user_id)
      @members = User.where(id: member_ids).index_by(&:id)
      @totals = StaffMessage.where(user_id: member_ids).group(:user_id).count
      @recent = StaffMessage.where(user_id: member_ids).includes(:author).newest_first.group_by(&:user_id)
                            .transform_values { it.first(SHOWN_PER_MEMBER).reverse }
      StaffMessage.replies.unread.where(user_id: member_ids).update_all(read_at: Time.current)
    end

    def respond
      member = User.find(params[:user_id])
      text = params[:message].to_s.strip
      return redirect_to admin_staff_messages_path, alert: "Write a message first." if text.empty?
      return redirect_to admin_staff_messages_path, alert: "Keep it under #{StaffMessage::MAX_LENGTH} characters." if text.length > StaffMessage::MAX_LENGTH

      Notices.staff_message(member, text: text, from: current_user)
      AdminAction.record(actor: current_user, target: member, action: "user.messaged", changes: { "message" => text })
      redirect_to admin_staff_messages_path, notice: "Response sent to #{member.display_name}."
    end
  end
end
