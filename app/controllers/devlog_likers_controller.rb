# frozen_string_literal: true

class DevlogLikersController < ApplicationController
  include PublicDevlogs

  before_action :set_devlog

  def index
    raise ActionController::RoutingError, "Not Found" unless @devlog.user_id == current_user.id

    @users = paginate(PeopleList.likers(@devlog).includes(avatar_attachment: :blob), per: 50)
  end
end
