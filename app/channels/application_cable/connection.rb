# frozen_string_literal: true

module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    # A map page sends about 12 commands a second at most; well past that is a script.
    COMMANDS_PER_SECOND = 50

    def connect
      self.current_user = find_user || reject_unauthorized_connection
    end

    # Counted before the command is queued, so a flood costs one comparison per frame, not a decode.
    def receive(websocket_message)
      return if @flooded

      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      @window_started, @commands = now, 0 if @window_started.nil? || now - @window_started >= 1
      @commands += 1
      return super if @commands <= COMMANDS_PER_SECOND

      @flooded = true
      close(reason: "too_many_messages", reconnect: false)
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
