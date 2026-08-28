# frozen_string_literal: true

# Lets the walkthrough pull a fresh board after finishing (which pays for the
# tutorial quest), rather than showing the stale copy drawn before that entry existed.
class QuestsController < ApplicationController
  def show
    render QuestBoardComponent.new(user: current_user), layout: false
  end
end
