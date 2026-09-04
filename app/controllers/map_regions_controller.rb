# frozen_string_literal: true

# Region detail pages for the clickable world map on /home (see WorldMap).
class MapRegionsController < ApplicationController
  def show
    @regions = WorldMap::STATES
    @region = @regions.find { |state| state["id"].to_s == params[:id] }
    raise ActiveRecord::RecordNotFound unless @region

    @campaign = Campaign.published.includes(:steps).find_by(region_id: @region["id"])
    return redirect_to overview_path unless @campaign

    @enrollment = current_user.campaign_enrollments.find_by(campaign: @campaign)
    @active_enrollment = current_user.campaign_enrollments.active
                                     .includes(:campaign).first
    load_trail_positions

    # Panel goes on the side away from the region; the wide zoom frame leaves
    # the region on its own side so the panel never covers it. Narrow screens
    # stack the panel under the map, so their frame is a square around the
    # region (swapped in by map_zoom_controller.js).
    @modal_side, @view_box = zoom_frame(@region)
    @narrow_view_box = narrow_frame(@region)
    load_trail_nodes
  end

  private

  # Where everyone enrolled here currently stands: users grouped by the step
  # they are on, finishers in their own bucket. Derived in Ruby — four
  # campaigns, small rows.
  def load_trail_positions
    steps = @campaign.steps.to_a
    @users_by_step = Hash.new { |hash, key| hash[key] = [] }
    @finishers = []

    @campaign.enrollments.includes(:user, :step_completions).find_each do |enrollment|
      if enrollment.completed?
        @finishers << enrollment.user
      else
        done = enrollment.step_completions.map(&:campaign_step_id).to_set
        step = steps.find { |s| done.exclude?(s.id) }
        @users_by_step[step.id] << enrollment.user if step
      end
    end
  end

  # Trail nodes render as an HTML overlay on the map stage, in map
  # coordinates (one extra point for the finish star). The component turns
  # them into percent of the wide frame for the no-JS render; the trail
  # controller repositions them whenever the frame changes.
  def load_trail_nodes
    @trail_points = WorldMap.trail_points(@region, @campaign.steps.size + 1)
  end

  def region_bounds(region)
    points = region["polygons"].flatten(1)
    min_x, max_x = points.map(&:first).minmax
    min_y, max_y = points.map(&:last).minmax
    [ min_x, max_x, min_y, max_y ]
  end

  def zoom_frame(region)
    min_x, max_x, min_y, max_y = region_bounds(region)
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

  # Square frame with the region filling ~80% of it, for the square stage
  # narrow screens use.
  def narrow_frame(region)
    min_x, max_x, min_y, max_y = region_bounds(region)
    side = [ [ max_x - min_x, max_y - min_y ].max / 0.8, WorldMap::HEIGHT ].min
    x = ((min_x + max_x) / 2.0 - side / 2).clamp(0, WorldMap::WIDTH - side)
    y = ((min_y + max_y) / 2.0 - side / 2).clamp(0, WorldMap::HEIGHT - side)

    [ x, y, side, side ].map { |n| n.round(2) }.join(" ")
  end

  def full_bleed? = true

  def footer? = false
end
