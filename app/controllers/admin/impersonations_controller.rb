# frozen_string_literal: true

module Admin
  class ImpersonationsController < BaseController
    def create
      user = User.find(params[:user_id])

      unless user.can_be_viewed_as?
        return redirect_to admin_user_path(user),
                           alert: "Staff and suspended accounts can't be viewed as another user."
      end

      AdminAction.record(actor: current_user, target: user, action: "user.impersonated")
      start_impersonating(user)
      redirect_to overview_path, notice: "Viewing as #{user.display_name}. Nothing can be changed in this mode."
    end
  end
end
