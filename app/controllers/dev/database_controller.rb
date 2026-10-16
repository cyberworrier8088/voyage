# frozen_string_literal: true

module Dev
  class DatabaseController < ApplicationController
    skip_before_action :require_authentication!, :require_onboarding!

    def reset
      DevReset.run!

      # Prevents a stale session[:user_id] pointing at a now-wiped user.
      reset_session
      redirect_to root_path, notice: "Database wiped and reseeded. Shop items, guides and campaigns untouched."
    end
  end
end
