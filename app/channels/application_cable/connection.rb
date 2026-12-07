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
      return nil if request.session[Impersonation::IMPERSONATOR_KEY].present?

      user = User.find_by(id: request.session[:user_id])
      return nil if user.nil? || user.suspended_at.present? || user.hackatime_restricted?
      return nil if Setting.current.rsvp_stage? && !user.admin?

      user
    end
  end
end
