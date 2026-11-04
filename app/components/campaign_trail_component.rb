# frozen_string_literal: true

class CampaignTrailComponent < Ui::BaseComponent
  include CampaignStepStates

  KIND_ICONS = { "ship_project" => :sailboat, "write_devlogs" => :quill, "comment_on_profile" => :bottle,
                 "comment_on_project" => :bottle, "follow_user" => :spyglass, "follow_project" => :compass,
                 "mutual_follow" => :arrow_path, "leave_guestbook_sticker" => :star, "find_rainbow_pot" => :sun,
                 "circuit_streak" => :circuit }.freeze

  def initialize(campaign:, enrollment:, layout:, view_box:, here: nil)
    @campaign = campaign
    @enrollment = enrollment
    @layout = layout
    @view_box = view_box.split.map(&:to_f)
    @here = here
  end

  private

  attr_reader :campaign, :enrollment, :layout, :here

  def here_class(key) = key == here ? "map-trail__node--here" : nil

  def steps = @steps ||= campaign.steps.select { |step| layout.points.key?(step.id) }

  def point_of(key) = layout.points.fetch(key)

  def finish_point = point_of(:finish)

  # A path's steps are numbered along that path's route; shared steps along the member's own route. Prize steps aren't numbered.
  def number(step)
    route = step.path ? campaign.route(step.path) : (@route ||= campaign.route_for(enrollment))
    route.reject(&:prize?).index(step).to_i + 1
  end

  def label(step)
    name = step.prize? ? "Prize" : "Step #{number(step)}"
    "#{name}: #{step.descriptor}#{", on #{step.path.name}" if step.path}"
  end

  def mark(step, state)
    return render(Ui::IconComponent.new(:chest)) if step.prize?
    return render(Ui::IconComponent.new(:check)) if state == :done

    render(Ui::IconComponent.new(KIND_ICONS.fetch(step.kind, :map_pin)))
  end

  def percent(point)
    vx, vy, vw, vh = @view_box
    [ ((point[0] - vx) / vw * 100).round(2), ((point[1] - vy) / vh * 100).round(2) ]
  end

  def position_style(point)
    x, y = percent(point)
    "left: #{x}%; top: #{y}%;"
  end

  def line_attrs(from, to)
    (x1, y1), (x2, y2) = percent(point_of(from)), percent(point_of(to))
    { x1: x1, y1: y1, x2: x2, y2: y2, data: { trail_target: "path", from: from, to: to } }
  end

  def arrow_style(from, to)
    (x1, y1), (x2, y2) = percent(point_of(from)), percent(point_of(to))
    "left: #{((x1 + x2) / 2).round(2)}%; top: #{((y1 + y2) / 2).round(2)}%;"
  end

  def line_class(from, to)
    off = [ from, to ].any? { |key| key != :finish && state_of(step_by_id(key)) == :off_path }
    off ? "map-trail__line--off" : nil
  end

  def step_by_id(id) = (@by_id ||= steps.index_by(&:id)).fetch(id)
end
