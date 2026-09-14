# frozen_string_literal: true

class QuestsController < ApplicationController
  def show
    render QuestBoardComponent.new(user: current_user), layout: false
  end
end
