# frozen_string_literal: true

class RsvpsController < ApplicationController
  skip_before_action :require_authentication!

  throttle to: 10, within: 1.minute, only: :create,
           with: -> { redirect_to root_path, alert: "You've tried that a few times. Wait a minute and try again." }

  def prelaunch_page? = true

  def create
    return redirect_to root_path unless rsvp_stage?

    email = params[:email].to_s.strip
    return redirect_to root_path, alert: "That email doesn't look right. Check it and try again." unless email.match?(URI::MailTo::EMAIL_REGEXP)

    Rsvp.record!(email, avatar_params)
    Onboarding::Applicant.new(session, current_user).save_avatar!(avatar_params) if avatar_params.present? && !signed_in?
    session[:rsvped] = true
    redirect_to root_path
  end

  private

  def avatar_params
    parts = params[:avatar]
    parts.is_a?(ActionController::Parameters) ? parts.permit(*Avatar::DEFAULT.keys) : {}
  end
end
