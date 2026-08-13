# frozen_string_literal: true

module Ui
  # A page that is also a panel in the overview's dialog.
  #
  # The three the rail opens onto — inventory, skills, leaderboard — each have
  # a real URL and render exactly once. The rail points a Turbo frame at that
  # URL, so what appears over the map is the page itself rather than a second
  # copy of it kept in step by hand. Deep links, the back button and someone
  # arriving with JavaScript off all get the same thing.
  #
  #   render Ui::HudComponent.new(title: "Inventory", href: inventory_path) do
  #     "body"
  #   end
  #
  # The only difference between the two renderings is the fullscreen control,
  # which is a plain link to the very address being displayed: in the dialog it
  # is the way out to the whole screen, and on the page it would point at where
  # you already are.
  class HudComponent < BaseComponent
    # Shared with the dialog in app/views/home/overview.html.erb and with
    # hud_controller.js. One name in one place, because a frame whose id does
    # not match its target does not error — the click just navigates the whole
    # page and the dialog never opens.
    FRAME = "hud"

    def initialize(title:, href:, subtitle: nil)
      @title = title
      @href = href
      @subtitle = subtitle
    end

    private

    attr_reader :title, :subtitle, :href

    # Whether this render is filling the dialog rather than standing on its own.
    #
    # Read off the request header rather than through `turbo_frame_request?`,
    # which is a controller concern: a component that asked the controller for
    # this would only work in controllers that had remembered to expose it.
    # Compared against our own frame rather than merely being present, so a
    # frame somewhere else on some later page cannot borrow the modal chrome.
    def in_the_dialog? = request.headers["Turbo-Frame"] == FRAME
  end
end
