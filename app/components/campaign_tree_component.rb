# frozen_string_literal: true

# Draws every step of a campaign as a labelled node: shared steps in one column, the fork's paths side by
# side, joined by right-angled lines that split below the last shared step and rejoin below the longest
# path. Coordinates are in units of 1/16rem so the SVG lines and the positioned nodes line up.
class CampaignTreeComponent < Ui::BaseComponent
  include CampaignStepStates

  UNIT = 16.0
  ROW = 36
  TOP = 22
  X0 = 34
  COL = 152
  MIN_WIDTH = 288
  KIND_ICONS = { "ship_project" => :sailboat, "write_devlogs" => :quill, "comment_on_profile" => :bottle,
                 "comment_on_project" => :bottle, "follow_user" => :spyglass, "follow_project" => :compass,
                 "mutual_follow" => :arrow_path, "leave_guestbook_sticker" => :star, "find_rainbow_pot" => :sun,
                 "circuit_streak" => :circuit }.freeze

  Node = Data.define(:step, :x, :y)
  Branch = Data.define(:path, :x)
  Segment = Data.define(:d, :css)

  def initialize(campaign:, enrollment:)
    @campaign = campaign
    @enrollment = enrollment
  end

  private

  attr_reader :campaign, :enrollment

  def before = @before ||= campaign.steps_before_fork

  def after = @after ||= campaign.steps_after_fork

  def columns = @columns ||= campaign.paths.map { |path| campaign.steps_on(path) }

  def forked? = columns.any?

  def fork_rows = columns.map(&:size).max.to_i

  def trunk_y(row) = TOP + ROW * row

  def split_y = before.any? ? trunk_y(before.size - 1) + 18 : TOP - 4

  def header_y = split_y + 18

  def fork_y(row) = split_y + 50 + ROW * row

  def merge_y = fork_rows.positive? ? fork_y(fork_rows - 1) + 26 : split_y + 50

  def after_y(row) = merge_y + 28 + ROW * row

  def finish_y = forked? ? after_y(after.size) : trunk_y(before.size)

  def x_of(index) = X0 + COL * index

  def width = [ MIN_WIDTH, x_of(columns.size - 1) + COL - 10 ].max

  def height = finish_y + 24

  def steering? = enrollment&.active? && forked? && !enrollment.path_locked?

  def targeted?(path) = enrollment&.campaign_path_id == path.id

  def branches = campaign.paths.each_with_index.map { |path, index| Branch.new(path: path, x: x_of(index)) }

  def picked_branch = branches.find { |branch| targeted?(branch.path) }

  def claimable?(step)
    @claimable ||= if enrollment
      enrollment.step_completions.includes(:campaign_step).select(&:prize_pending?).to_set(&:campaign_step_id)
    else
      Set.new
    end
    @claimable.include?(step.id)
  end

  def nodes
    @nodes ||= begin
      list = before.each_with_index.map { |step, row| Node.new(step: step, x: X0, y: trunk_y(row)) }
      columns.each_with_index do |column, index|
        column.each_with_index { |step, row| list << Node.new(step: step, x: x_of(index), y: fork_y(row)) }
      end
      after.each_with_index { |step, row| list << Node.new(step: step, x: X0, y: after_y(row)) }
      list
    end
  end

  def finish = @finish ||= Node.new(step: nil, x: X0, y: finish_y)

  def node_of(step) = nodes.find { |node| node.step == step }

  def branch?(node) = node.step.campaign_path_id.present?

  # Lines on paths not taken are drawn first so the taken path's lines sit on top where they share the trunk.
  def segments
    list = vertical_runs(before) + vertical_runs(after)
    list.concat(fork_segments) if forked?
    tail = forked? ? after.last : before.last
    list << joint(node_of(tail), finish) if tail
    list.sort_by { |segment| segment.css.include?("--off") ? 0 : 1 }
  end

  def vertical_runs(steps)
    steps.each_cons(2).map { |a, b| joint(node_of(a), node_of(b)) }
  end

  def joint(from, to, path: nil)
    Segment.new(d: "M#{from.x} #{from.y} V#{to.y}", css: line_class(from, to, path))
  end

  def fork_segments
    origin = before.any? ? node_of(before.last) : Node.new(step: nil, x: X0, y: split_y)
    rejoin = after.any? ? node_of(after.first) : finish
    branches.zip(columns).flat_map do |branch, column|
      x = branch.x
      if column.empty?
        next [ Segment.new(d: "M#{X0} #{origin.y} V#{split_y} H#{x} V#{merge_y} H#{X0} V#{rejoin.y}",
                           css: line_class(origin, rejoin, branch.path)) ]
      end

      first = node_of(column.first)
      last = node_of(column.last)
      [ Segment.new(d: "M#{X0} #{origin.y} V#{split_y} H#{x} V#{first.y}", css: line_class(origin, first, branch.path)),
        *column.each_cons(2).map { |a, b| joint(node_of(a), node_of(b), path: branch.path) },
        Segment.new(d: "M#{x} #{last.y} V#{merge_y} H#{X0} V#{rejoin.y}", css: line_class(last, rejoin, branch.path)) ]
    end
  end

  def box_style
    branch = picked_branch
    top = split_y + 6
    rem_style(left: branch.x - 24, top: top, width: COL - 14, height: merge_y - 8 - top)
  end

  def header_style(branch) = rem_style(left: branch.x + 14, top: header_y)

  def icon(node)
    return :chest if node.step.prize?
    return :check if state_of(node.step) == :done

    KIND_ICONS.fetch(node.step.kind, :map_pin)
  end

  def label(node)
    step = node.step
    parts = [ step.descriptor ]
    parts << "on #{step.path.name}" if step.path
    parts << "done" if state_of(step) == :done
    parts << "has a prize" if step.rewarding? && !step.prize?
    parts.join(", ")
  end

  def rem_style(**values) = values.map { |key, value| "#{key}: #{(value / UNIT).round(4)}rem;" }.join(" ")

  def size_style = rem_style(width: width, height: height)

  def position_style(node) = rem_style(left: node.x, top: node.y)

  def line_class(from, to, path = nil)
    css = [ "campaign-tree__line" ]
    if (to.step && state_of(to.step) == :done) || (to.step.nil? && enrollment&.completed?)
      css << "campaign-tree__line--done"
    elsif [ from, to ].any? { |node| node.step && state_of(node.step) == :off_path }
      css << "campaign-tree__line--off"
    elsif path && targeted?(path)
      css << "campaign-tree__line--picked"
    end
    css.join(" ")
  end
end
