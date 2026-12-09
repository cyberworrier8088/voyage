# frozen_string_literal: true

class RsvpsController < ApplicationController
  skip_before_action :require_authentication!

  throttle to: 10, within: 1.minute, only: :create, name: "create",
           with: -> { redirect_to root_path, alert: "You've tried that a few times. Wait a minute and try again." }
  throttle to: 20, within: 1.minute, only: :avatar, name: "avatar", with: -> { head :too_many_requests }

  def prelaunch_page? = true

  def create
    return redirect_to root_path unless rsvp_stage?

    email = params[:email].to_s.strip
    return redirect_to root_path, alert: "That email doesn't look right. Check it and try again." unless email.match?(URI::MailTo::EMAIL_REGEXP)

    rsvp = Rsvp.record!(email, avatar_params)
    Onboarding::Applicant.new(session, current_user).save_avatar!(avatar_params) if avatar_params.present? && !signed_in?
    session[:rsvped] = rsvp.email
    redirect_to root_path
  end

  def avatar
    parts = Avatar.normalize(avatar_params, unlocked: [ Rsvp::REWARD ])
    send_data Avatar.compose(parts, overlay: true), filename: "voyage-avatar.png", type: "image/png",
                                                    disposition: "attachment"
  end

  private

  def avatar_params
    parts = params[:avatar]
    parts.is_a?(ActionController::Parameters) ? parts.permit(*Avatar.permitted_keys) : {}
  end
end
