# frozen_string_literal: true

module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    # A map page sends about 12 commands a second at most; well past that is a script.
    COMMANDS_PER_SECOND = 50
    # A tab opens one socket, so this is how many map tabs one member can have open on one web
    # process. Counted per process, so the limit across all replicas is this times the replicas.
    SOCKETS_PER_USER = 8

    # Sockets open per member on this process. Connections open on several worker threads at once,
    # so the check and the count happen together under the lock.
    @sockets = Hash.new(0)
    @sockets_lock = Mutex.new

    def self.open_socket(user_id)
      @sockets_lock.synchronize do
        next false if @sockets[user_id] >= SOCKETS_PER_USER

        @sockets[user_id] += 1
        true
      end
    end

    def self.close_socket(user_id)
      @sockets_lock.synchronize do
        @sockets[user_id] -= 1
        @sockets.delete(user_id) if @sockets[user_id] <= 0
      end
    end

    def connect
      self.current_user = find_user || reject_unauthorized_connection
      return @counted = true if self.class.open_socket(current_user.id)

      # A socket whose network vanished is counted until the server notices, so a real tab
      # turned away here tries again later.
      close(reason: "too_many_connections", reconnect: true)
      reject_unauthorized_connection
    end

    def disconnect
      self.class.close_socket(current_user.id) if @counted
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
