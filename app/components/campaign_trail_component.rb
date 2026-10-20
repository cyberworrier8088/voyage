# frozen_string_literal: true

class CampaignTrailComponent < Ui::BaseComponent
  include CampaignStepStates

  FACINGS = %w[east southeast south southwest west northwest north northeast].freeze

  # Art exists for the west-facing side and three-quarter views; east-facing ones are mirrored.
  SPRITE_ART = {
    "south" => [ "south", false ], "north" => [ "north", false ],
    "west" => [ "west", false ], "east" => [ "west", true ],
    "southwest" => [ "southwest", false ], "southeast" => [ "southwest", true ],
    "northwest" => [ "northwest", false ], "northeast" => [ "northwest", true ]
  }.freeze

  def initialize(campaign:, enrollment:, points:, view_box:)
    @campaign = campaign
    @enrollment = enrollment
    @points = points
    @view_box = view_box.split.map(&:to_f)
  end

  private

  attr_reader :campaign, :enrollment, :points

  def steps = @steps ||= campaign.steps.to_a

  def step_points = points.first(steps.length)

  def finish_point = points.last

  def sprite
    return @sprite if defined?(@sprite)

    @sprite = if enrollment&.completed?
      sprite_at(finish_point, "south")
    elsif current_step
      index = steps.index(current_step)
      sprite_at(step_points[index], facing(step_points[index], points[index + 1]))
    end
  end

  def sprite_at(point, facing)
    still, mirrored = SPRITE_ART.fetch(facing)
    { point: point, facing: facing, still: still, walk: still == "northwest" ? "north" : still, mirrored: mirrored }
  end

  def facing(from, to)
    angle = Math.atan2(to[1] - from[1], to[0] - from[0])
    FACINGS[(angle / (Math::PI / 4)).round % 8]
  end

  def percent(point)
    vx, vy, vw, vh = @view_box
    [ ((point[0] - vx) / vw * 100).round(2), ((point[1] - vy) / vh * 100).round(2) ]
  end

  def position_style(point)
    x, y = percent(point)
    "left: #{x}%; top: #{y}%;"
  end
end
