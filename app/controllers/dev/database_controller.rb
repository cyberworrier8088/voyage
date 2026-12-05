# frozen_string_literal: true

module Dev
  class DatabaseController < ApplicationController
    skip_before_action :require_onboarding!
    before_action :require_admin!

    def reset
      DevReset.run!

      # Prevents a stale session[:user_id] pointing at a now-wiped user.
      reset_session
      redirect_to root_path, notice: "Database wiped and reseeded. Shop items, guides and campaigns untouched."
    rescue DevReset::Refused => e
      redirect_to root_path, alert: e.message
    end
  end
end
