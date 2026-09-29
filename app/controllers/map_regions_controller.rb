# frozen_string_literal: true

class MapRegionsController < ApplicationController
  include MapCampaigns
  include CurrentCircuit

  def show
    region = WorldMap::STATES.find { |state| state["id"].to_s == params[:id] }
    raise ActiveRecord::RecordNotFound unless region
    return redirect_to overview_path unless Campaign.published.exists?(region_id: region["id"])

    load_map_campaigns
    load_current_circuit
    @focus_region = region
    @locked = submissions_locked?
    render "home/overview"
  end

  private

  def full_bleed? = true
end
