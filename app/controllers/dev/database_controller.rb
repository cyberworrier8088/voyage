# frozen_string_literal: true

module Dev
  # The reset button in the settings panel. Only exists in development: the route
  # is drawn inside a `Rails.env.development?` guard, so in any other
  # environment this class is unreachable rather than merely refused.
  class DatabaseController < ApplicationController
    # Both gates skipped on purpose. The point of the button is to get out of a
    # bad state, and a half-onboarded or signed-out session is one of the states
    # you might want out of.
    skip_before_action :require_authentication!, :require_onboarding!

    def reset
      DevReset.run!

      # The user this session points at no longer exists, and a stale
      # `session[:user_id]` would show a signed-in shell over an empty database.
      reset_session
      redirect_to root_path, notice: "Database wiped and reseeded. Prize catalogue untouched."
    end
  end
end
