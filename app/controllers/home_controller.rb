# frozen_string_literal: true

# `show` is the front gate at `/`. `overview` is the home page at `/home`.
class HomeController < ApplicationController
  skip_before_action :require_authentication!, only: :show

  def show
  end

  def overview
    @locked = submissions_locked?
    @regions = WorldMap::STATES
    @unlocked_region_ids = Campaign.published.pluck(:region_id).to_set
  end

  private

  def gate? = action_name == "show"

  # The gate has one control regardless of session state; showing the
  # sidebar there would hang the whole nav down the side of a main menu.
  def sidebar_links? = !gate?

  def full_bleed? = true

  def footer? = gate?
end
