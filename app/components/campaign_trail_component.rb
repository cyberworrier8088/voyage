# frozen_string_literal: true

class CampaignTrailComponent < Ui::BaseComponent
  include CampaignStepStates

  def initialize(campaign:, enrollment:, points:, view_box:)
    @campaign = campaign
    @enrollment = enrollment
    @points = points
    @view_box = view_box.split.map(&:to_f)
  end

  private

  attr_reader :campaign, :enrollment, :points

  def steps = @steps ||= campaign.route_for(enrollment)

  def step_points = points.first(steps.length)

  def finish_point = points.last

  def percent(point)
    vx, vy, vw, vh = @view_box
    [ ((point[0] - vx) / vw * 100).round(2), ((point[1] - vy) / vh * 100).round(2) ]
  end

  def position_style(point)
    x, y = percent(point)
    "left: #{x}%; top: #{y}%;"
  end
end
