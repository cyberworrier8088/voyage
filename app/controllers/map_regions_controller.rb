# frozen_string_literal: true

# Region detail pages for the clickable world map on /home (see WorldMap).
class MapRegionsController < ApplicationController
  def show
    @regions = WorldMap::STATES
    @region = @regions.find { |state| state["id"].to_s == params[:id] }
    raise ActiveRecord::RecordNotFound unless @region

    # Modal goes on the side away from the region; the zoom frame leaves the
    # region on its own side so the modal never covers it.
    @modal_side, @view_box = zoom_frame(@region)
  end

  private

  def zoom_frame(region)
    points = region["polygons"].flatten(1)
    min_x, max_x = points.map(&:first).minmax
    min_y, max_y = points.map(&:last).minmax
    center_x = (min_x + max_x) / 2.0
    center_y = (min_y + max_y) / 2.0

    side = center_x < WorldMap::WIDTH / 2 ? :right : :left

    # Region takes ~half the frame width with vertical breathing room.
    width = [ (max_x - min_x) / 0.52, (max_y - min_y) * 1.3 * WorldMap::ASPECT ].max
    width = [ width, WorldMap::WIDTH ].min
    height = width / WorldMap::ASPECT

    # Region center sits at 35% (modal right) or 65% (modal left) of the frame.
    x = center_x - width * (side == :right ? 0.35 : 0.65)
    y = center_y - height / 2
    x = x.clamp(0, WorldMap::WIDTH - width)
    y = y.clamp(0, WorldMap::HEIGHT - height)

    [ side, [ x, y, width, height ].map { |n| n.round(2) }.join(" ") ]
  end

  def full_bleed? = true

  def footer? = false
end
