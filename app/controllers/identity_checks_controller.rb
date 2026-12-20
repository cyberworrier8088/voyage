# frozen_string_literal: true

class IdentityChecksController < ApplicationController
  throttle to: 5, within: 1.minute, by: -> { current_user.id }, with: -> { throttled_form }

  def create
    checked = current_user.identity_verified? || current_user.refresh_verification!
    redirect_back_or_to overview_path, **result(checked)
  end

  private

  def result(checked)
    if !checked
      { alert: "We couldn't check with Hack Club Auth. Sign out and sign in again, then retry." }
    elsif current_user.identity_verified?
      { notice: "Hack Club Auth says you're verified. Shipping is unlocked!" }
    elsif current_user.verification_ineligible?
      { alert: "Hack Club Auth marked your account as not eligible. You can't ship projects." }
    elsif current_user.id_verified?
      { alert: "Hack Club Auth verified your ID, but it doesn't mark your account as eligible for programs. " \
               "Ask Hack Club Auth support or a Voyage organizer for help." }
    elsif current_user.verification_pending?
      { alert: "Hack Club Auth is still reviewing the ID you submitted." }
    else
      { alert: "Hack Club Auth doesn't have a verified ID for you yet." }
    end
  end
end
