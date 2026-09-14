# frozen_string_literal: true

class NotificationsController < ApplicationController
  def read
    current_user.notifications.unread.update_all(read_at: Time.current)
    head :no_content
  end
end
