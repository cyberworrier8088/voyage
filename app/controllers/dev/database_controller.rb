# frozen_string_literal: true

module Dev
  # Dev-only reset button; route is gated behind Rails.env.development?, unreachable elsewhere.
  class DatabaseController < ApplicationController
    # Skipped so this works even from a signed-out or half-onboarded session.
    skip_before_action :require_authentication!, :require_onboarding!

    def reset
      DevReset.run!

      # Prevents a stale session[:user_id] pointing at a now-wiped user.
      reset_session
      redirect_to root_path, notice: "Database wiped and reseeded. Prize catalogue untouched."
    end
  end
end
