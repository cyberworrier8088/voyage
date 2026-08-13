# frozen_string_literal: true

module Ui
  # The shape the three side rooms share: inventory, skills, leaderboard.
  #
  #   render Ui::HudComponent.new(title: "Inventory", subtitle: "…") do
  #     "body"
  #   end
  #
  # These used to open in a <dialog> over the map, loaded through a Turbo frame
  # pointed at their real addresses. The frame is gone and the keys are plain
  # links again: a room you can be *in* has a URL you can send someone, a back
  # button that means what it says, and a page that does not have to render two
  # ways depending on which header the request arrived with. The rail marks
  # whichever one you are in, the same as it does for every other destination,
  # which the dialog could never do because the rail never moved.
  #
  # `href:` was the fullscreen link out of the dialog and is not taken any more.
  class HudComponent < BaseComponent
    def initialize(title:, subtitle: nil)
      @title = title
      @subtitle = subtitle
    end

    private

    attr_reader :title, :subtitle
  end
end
