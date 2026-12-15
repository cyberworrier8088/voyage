# frozen_string_literal: true

class HeartbeatsController < ApplicationController
  skip_before_action :require_launch!, :require_hackatime_standing!, :require_onboarding!
  throttle to: 10, within: 1.minute, by: -> { current_user&.id || request.remote_ip }, with: -> { head :too_many_requests }

  def create
    unless impersonating?
      PageActivity.record!(current_user, page: PageActivity.page_for(params[:path]))
      current_user.tbh_game&.with_lock { current_user.tbh_game.sync!(0, claim: false) }
    end
    head :no_content
  end
end
