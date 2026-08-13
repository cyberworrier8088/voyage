# frozen_string_literal: true

# Two screens on one address.
#
# Signed out it is the front gate: a game's main menu, one wordmark and one
# button, with the email question on the way through. See
# app/views/home/show.html.erb.
#
# Signed in it is the overworld you land on once there is a save file — the
# map, and a rail of keys onto the things you are carrying. See
# app/views/home/overview.html.erb. It used to be the gate again with the
# question swapped for a door, which meant the first thing anybody saw after
# signing in was the screen they had just come through.
class HomeController < ApplicationController
  skip_before_action :require_authentication!, only: :show

  def show
    render :overview if signed_in?
  end

  private

  # The gate is a landing page whose only destination is its own sign-in
  # button, so a signpost there would point at nothing. The overview is inside
  # the app and keeps it: it is a home screen, not a cutscene, and it is the
  # one place the rest of the app has to be reachable from.
  def sidebar? = signed_in?

  # Both of them run edge to edge and set their own height.
  def full_bleed? = true

  # The overview fills the window by design, so anything after it is a
  # scrollbar rather than a footer. The gate keeps its colophon.
  def footer? = !signed_in?
end
