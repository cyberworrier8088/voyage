# frozen_string_literal: true

class MapRegionsController < ApplicationController
  include MapCampaigns
  include CurrentCircuit

  def show
    islet = WorldMap::ISLETS.include?(params[:id]) &&
            (WorldMap::FAIRGROUNDS_ISLETS.exclude?(params[:id]) || fairgrounds?)
    @focus_region = islet ? { "id" => params[:id] } : region

    load_map_campaigns
    load_current_circuit
    @fish_records = FishCatch.records_for(current_user)
    @fish_counts = FishCatch.counts_for(current_user)
    @arcade_records = ArcadeRun.records_for(current_user) if fairgrounds?
    @message_boats = MessageBoat.by_area if fairgrounds?
    load_tbh_game
    @locked = submissions_locked?
    load_map_weather
    render "home/overview"
  end

  private

  def region
    WorldMap::STATES.find { |state| state["id"].to_s == params[:id] } or raise ActiveRecord::RecordNotFound
  end

  def full_bleed? = true
end
