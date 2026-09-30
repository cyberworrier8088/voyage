# frozen_string_literal: true

class CampaignTrailComponent < Ui::BaseComponent
  include CampaignStepStates

  def initialize(campaign:, enrollment:, crowds:, points:, view_box:)
    @campaign = campaign
    @enrollment = enrollment
    @crowds = crowds
    @points = points
    @view_box = view_box.split.map(&:to_f)
  end

  private

  attr_reader :campaign, :enrollment, :crowds, :points

  def finishers = crowds.finished(campaign)

  def steps = @steps ||= campaign.steps.to_a

  def step_points = points.first(steps.length)

  def finish_point = points.last

  def users_on(step) = crowds.on_step(step)

  def percent(point)
    vx, vy, vw, vh = @view_box
    [ ((point[0] - vx) / vw * 100).round(2), ((point[1] - vy) / vh * 100).round(2) ]
  end

  def position_style(point)
    x, y = percent(point)
    "left: #{x}%; top: #{y}%;"
  end

  def popover_side(point) = percent(point).first > 55 ? :left : :right
end
