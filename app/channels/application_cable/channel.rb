# frozen_string_literal: true

module ApplicationCable
  class Channel < ActionCable::Channel::Base
    # A channel's public `subscribed` override would otherwise be callable from the browser, adding
    # another stream each time.
    def self.action_methods = super - %w[subscribed unsubscribed]

    # Rails assumes the client sent an object and raises on anything else, which Sentry reports.
    def perform_action(data)
      super if data.is_a?(Hash)
    end
  end
end
