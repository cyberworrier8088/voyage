# frozen_string_literal: true

module ApplicationCable
  class Channel < ActionCable::Channel::Base
    # A map page holds two; distinct identifiers would otherwise let one socket open any number,
    # each getting every broadcast.
    SUBSCRIPTIONS_PER_SOCKET = 10

    before_subscribe do
      next if connection.subscriptions.identifiers.size <= SUBSCRIPTIONS_PER_SOCKET

      reject
      throw :abort
    end

    # A channel's public `subscribed` override would otherwise be callable from the browser, adding
    # another stream each time.
    def self.action_methods = super - %w[subscribed unsubscribed]

    # Rails assumes the client sent an object with a string action and raises on anything else,
    # filling the error log with a backtrace per message.
    def perform_action(data)
      super if data.is_a?(Hash) && (data["action"].nil? || data["action"].is_a?(String))
    end
  end
end
