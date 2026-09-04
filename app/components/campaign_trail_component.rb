# frozen_string_literal: true

# The campaign's step trail, drawn on the map itself: one clickable node per
# step (done / current / ahead for the viewer) plus a finish star, joined by
# a dashed path. Each node opens a popover with the step's details. Nodes
# ship positioned for the wide zoom frame; trail_controller.js moves them
# whenever map_zoom_controller.js changes the frame.
class CampaignTrailComponent < Ui::BaseComponent
  include CampaignStepStates

  def initialize(campaign:, enrollment:, users_by_step:, finishers:, points:, view_box:)
    @campaign = campaign
    @enrollment = enrollment
    @users_by_step = users_by_step
    @finishers = finishers
    @points = points
    @view_box = view_box.split.map(&:to_f)
  end

  private

  attr_reader :campaign, :enrollment, :users_by_step, :finishers, :points

  def steps = @steps ||= campaign.steps.to_a

  def step_points = points.first(steps.length)

  def finish_point = points.last

  def users_on(step) = users_by_step.fetch(step.id, [])

  # Map coordinates as percent of the wide frame.
  def percent(point)
    vx, vy, vw, vh = @view_box
    [ ((point[0] - vx) / vw * 100).round(2), ((point[1] - vy) / vh * 100).round(2) ]
  end

  def position_style(point)
    x, y = percent(point)
    "left: #{x}%; top: #{y}%;"
  end

  # Popovers open toward the map's middle so they stay inside the stage.
  def popover_side(point) = percent(point).first > 55 ? :left : :right
end
