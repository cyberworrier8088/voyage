# frozen_string_literal: true

# The board on its own, for the walkthrough to pull a fresh copy of once it has
# finished. Finishing is what pays for the tutorial quest, and the copy already
# on the home screen was drawn before that entry existed, so without this the
# card sits at 0 of 1 until the next page load.
class QuestsController < ApplicationController
  def show
    render QuestBoardComponent.new(user: current_user), layout: false
  end
end
