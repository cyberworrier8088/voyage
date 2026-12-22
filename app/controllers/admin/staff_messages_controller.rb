# frozen_string_literal: true

module Admin
  class StaffMessagesController < BaseController
    def index
      @replies = paginate(StaffMessage.replies.includes(:user).newest_first, per: 50)
      @unread_ids = @replies.reject(&:read?).map(&:id).to_set
      StaffMessage.where(id: @unread_ids).update_all(read_at: Time.current) if @unread_ids.any?
    end
  end
end
