# frozen_string_literal: true

# The two screens at the front of the app, one address each.
#
# `show` is the front gate at `/`: a game's main menu, one wordmark and one
# button, with the email question on the way through.
#
# `overview` is the home page at `/home`: the map, and a sidebar of keys onto the
# things you are carrying. It is where a save file lands.
class HomeController < ApplicationController
  skip_before_action :require_authentication!, only: :show

  # The gate is the same screen either way. A session does not get bounced off
  # it: the letter and the fire are the program's pitch, and somebody already
  # signed in is allowed to come back and look at them. All that changes is the
  # one control, where the sign-in form becomes a door onto the home page.
  def show
  end

  # The map, plus the three things hung on it: how much of the round is left,
  # the one act to do next, and the board of standing acts. All three read the
  # ledger and none of them write, so this stays a GET that can be refreshed
  # without consequence.
  def overview
    @locked = submissions_locked?
  end

  private

  def gate? = action_name == "show"

  # The gate is a main menu, and a main menu has one control on it. Signed out
  # the sidebar is empty anyway; signed in it would hang the whole home page down
  # the side of the pitch, which is the one screen that should not offer
  # anywhere to go but through. The corner keys stay, because those are the app
  # talking about itself, not places to go.
  def sidebar_links? = !gate?

  # Both of them run edge to edge and set their own height.
  def full_bleed? = true

  # The overview fills the window by design, so anything after it is a
  # scrollbar rather than a footer. The gate keeps its colophon.
  def footer? = gate?
end
