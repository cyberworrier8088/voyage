# frozen_string_literal: true

class FollowerListsController < ApplicationController
  LISTS = %w[followers following].freeze

  def show
    @list = params[:list]
    own = current_user.username.present? && Usernames.normalize(params[:username]) == current_user.username
    raise ActionController::RoutingError, "Not Found" unless own && LISTS.include?(@list)

    @users = paginate(PeopleList.public_send(@list, current_user).includes(avatar_attachment: :blob), per: 50)
  end
end
