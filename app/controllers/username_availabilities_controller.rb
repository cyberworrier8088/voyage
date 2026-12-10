# frozen_string_literal: true

class UsernameAvailabilitiesController < ApplicationController
  skip_before_action :require_authentication!

  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def onboarding_exempt? = true

  def show
    name = Usernames.normalize(params[:name])
    render json: { name: name, status: status_for(name) }
  end

  private

  def status_for(name)
    return "invalid" unless name.to_s.match?(Usernames::FORMAT)
    return "profane" if Usernames.profane?(name)
    return "reserved" if Usernames.reserved?(name)
    return "available" if signed_in? && current_user.username == name

    Usernames.taken?(name) ? "taken" : "available"
  end
end
