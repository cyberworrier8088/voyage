# frozen_string_literal: true

module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = find_user || reject_unauthorized_connection
    end

    private

    # Same rule as the controllers: a suspended or Hackatime-banned account is not signed in anywhere.
    def find_user
      user = User.find_by(id: request.session[:user_id])
      user if user && user.suspended_at.nil? && !user.hackatime_restricted?
    end
  end
end
