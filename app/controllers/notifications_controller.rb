# frozen_string_literal: true

class NotificationsController < ApplicationController
  def index
    @pinned = current_user.notifications.pinned.newest_first.to_a
    @notifications = paginate(current_user.notifications.unpinned.newest_first.includes(:subject))
    current_user.notifications.unread.update_all(read_at: Time.current) unless impersonating?
  end

  def read
    current_user.notifications.unread.update_all(read_at: Time.current)
    head :no_content
  end
end
