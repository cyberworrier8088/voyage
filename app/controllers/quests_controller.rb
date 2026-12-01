# frozen_string_literal: true

class QuestsController < ApplicationController
  def show
    return redirect_to overview_path unless turbo_frame_request?

    render QuestBoardComponent.new(user: current_user), layout: false
  end
end
