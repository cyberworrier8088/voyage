# frozen_string_literal: true

class HackatimeRestrictionsController < ApplicationController
  def hackatime_restriction_exempt? = true

  def onboarding_exempt? = true

  def show
    return redirect_to(overview_path) unless current_user.hackatime_restricted?

    render status: :forbidden
  end

  private

  def sidebar_links? = false
end
