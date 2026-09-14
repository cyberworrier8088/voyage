# frozen_string_literal: true

module Admin
  # Every admin controller inherits from here, so the authorization check cannot be forgotten on a new action.
  class BaseController < ApplicationController
    before_action :require_admin!
    layout "admin"

    private

    def require_super_admin!
      return if current_user&.super_admin?

      redirect_to admin_root_path, alert: "That page is for super admins."
    end
  end
end
