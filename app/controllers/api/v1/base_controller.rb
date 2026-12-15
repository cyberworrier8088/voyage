# frozen_string_literal: true

module Api
  module V1
    # Not an ApplicationController: its browser check answers 406 to scripts, and its filters are all session-based.
    class BaseController < ActionController::API
      include Throttling

      KEY_LIMIT = 60

      # Runs before the key lookup so a guessing flood is bounded by the rate limit itself.
      throttle to: 300, within: 1.minute, name: "api-ip",
               with: -> { render_error :too_many_requests, "Rate limit exceeded." }
      before_action :require_launch!
      before_action :require_api_key!
      throttle to: KEY_LIMIT, within: 1.minute, name: "api-key", by: -> { @key_owner.id },
               with: -> { render_error :too_many_requests, "Rate limit exceeded. The limit is #{KEY_LIMIT} requests a minute." }

      rescue_from ActiveRecord::RecordNotFound do
        render_error :not_found, "Not found."
      end

      private

      def require_launch!
        render_error :forbidden, "The API isn't open yet." if Setting.current.rsvp_stage?
      end

      def require_api_key!
        @key_owner = User.find_by_api_key(request.authorization.to_s[/\ABearer (\S+)\z/, 1])
        if @key_owner.nil?
          return render_error(:unauthorized, "Missing or unknown API key. Send it as `Authorization: Bearer <key>`.")
        end
        return unless @key_owner.suspended? || @key_owner.hackatime_restricted?

        render_error :forbidden, "This account is suspended or restricted."
      end

      def render_error(status, message) = render(json: { error: message }, status: status)
    end
  end
end
