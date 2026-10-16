# frozen_string_literal: true

class MapRegionsController < ApplicationController
  include MapCampaigns
  include CurrentCircuit

  def show
    @focus_region = %w[fishing tbh].include?(params[:id]) ? { "id" => params[:id] } : campaign_region
    return redirect_to overview_path unless @focus_region

    load_map_campaigns
    load_current_circuit
    @fish_records = FishCatch.records_for(current_user)
    load_tbh_game
    @locked = submissions_locked?
    load_map_weather
    render "home/overview"
  end

  private

  def campaign_region
    region = WorldMap::STATES.find { |state| state["id"].to_s == params[:id] }
    raise ActiveRecord::RecordNotFound unless region
    region if Campaign.published.exists?(region_id: region["id"])
  end

  def full_bleed? = true
end
