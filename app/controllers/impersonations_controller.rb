# frozen_string_literal: true

class ImpersonationsController < ApplicationController
  def onboarding_exempt? = true

  def hackatime_restriction_exempt? = true

  def destroy
    return redirect_to root_path unless impersonating?

    target = current_user
    admin = stop_impersonating
    return redirect_to root_path, notice: "Signed out." unless admin

    AdminAction.record(actor: admin, target: target, action: "user.impersonation_stopped") if target

    redirect_to(target ? admin_user_path(target) : admin_root_path, notice: "Back to your own account.")
  end

  private

  def impersonation_write_allowed? = true
end
