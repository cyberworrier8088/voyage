# frozen_string_literal: true

# Draws every step of a campaign as a node: shared steps in one column, the fork's paths side by side,
# joined by lines, the finish at the bottom. Positions are percentages of the box so the lines and the
# nodes share one coordinate space.
class CampaignTreeComponent < Ui::BaseComponent
  include CampaignStepStates

  ROW = 18
  TOP = 8
  KIND_ICONS = { "ship_project" => :flag, "write_devlogs" => :pencil, "comment_on_profile" => :chat_bubble,
                 "comment_on_project" => :chat_bubble, "follow_user" => :user, "follow_project" => :heart,
                 "mutual_follow" => :arrow_path, "leave_guestbook_sticker" => :star, "find_rainbow_pot" => :sun,
                 "circuit_streak" => :circuit }.freeze

  Node = Data.define(:step, :x, :y)
  Arrow = Data.define(:path, :x, :y, :angle)

  def initialize(campaign:, enrollment:)
    @campaign = campaign
    @enrollment = enrollment
  end

  private

  attr_reader :campaign, :enrollment

  def before = @before ||= campaign.steps_before_fork

  def after = @after ||= campaign.steps_after_fork

  def columns = @columns ||= campaign.paths.map { |path| campaign.steps_on(path) }

  def fork_rows = columns.map(&:size).max.to_i

  # A fork at the very start gets an empty first row so its arrows have somewhere to point from.
  def lead = before.empty? && columns.any? ? 1 : 0

  def row_count = lead + before.size + fork_rows + after.size + 1

  def height = TOP * 2 + ROW * (row_count - 1)

  def y_of(row) = TOP + ROW * (row + lead)

  def steering? = enrollment&.active? && campaign.forked? && !enrollment.path_locked?

  def targeted?(path) = enrollment.campaign_path_id == path.id

  def claimable?(step)
    @claimable ||= if enrollment
      enrollment.step_completions.includes(:campaign_step).select(&:prize_pending?).to_set(&:campaign_step_id)
    else
      Set.new
    end
    @claimable.include?(step.id)
  end

  def arrows
    return [] unless steering?

    origin = before.any? ? node_of(before.last) : Node.new(step: nil, x: 50, y: y_of(-1))
    campaign.paths.zip(columns).filter_map do |path, column|
      next if column.empty?

      target = node_of(column.first)
      dx = target.x - origin.x
      dy = target.y - origin.y
      Arrow.new(path: path, x: origin.x + dx / 2, y: origin.y + dy / 2, angle: Math.atan2(dy, dx) * 180 / Math::PI)
    end
  end

  def nodes
    @nodes ||= begin
      list = before.each_with_index.map { |step, row| Node.new(step: step, x: 50, y: y_of(row)) }
      columns.each_with_index do |column, index|
        x = (index + 0.5) * 100.0 / columns.size
        column.each_with_index do |step, row|
          list << Node.new(step: step, x: x, y: y_of(before.size + row))
        end
      end
      after.each_with_index do |step, row|
        list << Node.new(step: step, x: 50, y: y_of(before.size + fork_rows + row))
      end
      list
    end
  end

  def finish = @finish ||= Node.new(step: nil, x: 50, y: y_of(row_count - 1))

  def node_of(step) = nodes.find { |node| node.step == step }

  def edges
    @edges ||= begin
      pairs = before.each_cons(2).to_a + after.each_cons(2).to_a
      columns.each do |column|
        pairs.concat(column.each_cons(2).to_a)
        pairs << [ before.last, column.first ] if before.any? && column.any?
        pairs << [ column.last, after.first ] if after.any? && column.any?
      end
      pairs.map { |a, b| [ node_of(a), node_of(b) ] }
    end
  end

  def finish_edges
    tails = after.any? ? [ after.last ] : (columns.any? ? columns.filter_map(&:last) : [ before.last ].compact)
    tails.map { |step| [ node_of(step), finish ] }
  end

  def icon(node)
    return :gift if node.step.prize?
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

  def size_style = "width: #{[ columns.size, 1 ].max * 4.5}rem; height: #{(height * 3.5 / ROW).round(2)}rem;"

  def position_style(node) = "left: #{node.x.round(2)}%; top: #{(node.y * 100.0 / height).round(2)}%;"

  def arrow_style(arrow) = "#{position_style(arrow)} --angle: #{arrow.angle.round(1)}deg;"

  def line_attrs(from, to)
    { x1: from.x.round(2), y1: from.y.round(2), x2: to.x.round(2), y2: to.y.round(2) }
  end

  def line_class(from, to)
    return "campaign-tree__line--done" if to.step && state_of(to.step) == :done
    return "campaign-tree__line--done" if to.step.nil? && enrollment&.completed?
    return "campaign-tree__line--off" if [ from, to ].any? { |node| node.step && state_of(node.step) == :off_path }

    ""
  end
end
