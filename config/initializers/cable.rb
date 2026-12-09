# frozen_string_literal: true

Rails.application.configure do
  origin = Rails.application.config.app_url
  origin = origin.sub(/\Ahttp:/, "https:") if config.force_ssl
  local = Rails.env.local? ? [ %r{\Ahttps?://(localhost|127\.0\.0\.1)(:\d+)?\z} ] : []
  config.action_cable.allowed_request_origins = [ origin, *local ]
end

require "websocket/driver"

# websocket-driver accepts 64 MB frames unless told otherwise, and Action Cable never tells it.
# Every real command is well under 1 KB.
module CableFrameLimit
  MAX_BYTES = 16.kilobytes

  def rack(socket, options = {})
    return super unless socket.is_a?(ActionCable::Connection::ClientSocket)

    super(socket, { max_length: MAX_BYTES }.merge(options))
  end
end

WebSocket::Driver.singleton_class.prepend(CableFrameLimit)

# The batching timer would otherwise outlive the reloaded code that started it.
Rails.application.reloader.before_class_unload { MapParty::Moves.reset! }
