# frozen_string_literal: true

class NotificationsController < ApplicationController
  def index
    @notifications = paginate(current_user.notifications.newest_first.includes(:subject))
    current_user.notifications.unread.update_all(read_at: Time.current) unless impersonating?
  end

  def read
    current_user.notifications.unread.update_all(read_at: Time.current)
    head :no_content
  end
end
