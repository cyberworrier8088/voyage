# frozen_string_literal: true

class StaffMessagesController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, by: -> { current_user.id }, with: -> { throttled_form }

  def index
    @can_reply = current_user.staff_messages.from_staff.exists?
    @messages = paginate(current_user.staff_messages.newest_first.includes(:author), per: 30)
    current_user.staff_messages.from_staff.unread.update_all(read_at: Time.current) unless impersonating?
  end

  def create
    return head :forbidden if impersonating?
    return redirect_to staff_messages_path, alert: "Replies open once staff send you a message." unless current_user.staff_messages.from_staff.exists?

    message = current_user.staff_messages.new(author: current_user, reply: true, body: params[:message].to_s.strip)
    if message.save
      redirect_to staff_messages_path, notice: "Reply sent."
    else
      redirect_to staff_messages_path, alert: message.errors.full_messages.to_sentence
    end
  end
end
