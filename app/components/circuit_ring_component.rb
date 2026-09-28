# frozen_string_literal: true

# The week drawn as a ring: members sit on a regular polygon (two make a line, three a triangle, up to a
# pentagon) and each edge takes the colour of the lesser of its two ends, so the ring only turns gold when everyone has.
# `empty_seats` adds unfilled positions, drawn faint, for a circuit that is still forming.
class CircuitRingComponent < ViewComponent::Base
  SIZE = 360
  RADIUS = 122
  NODE = 32
  LABEL_HALF_WIDTH = 70
  RANK = { empty: -1, grey: 0, blue: 1, gold: 2 }.freeze

  Node = Data.define(:member, :x, :y, :state) do
    def empty? = state == :empty
  end

  def initialize(members:, threshold_hours:, empty_seats: 0)
    @members = members
    @threshold_hours = threshold_hours
    @empty_seats = empty_seats
  end

  def nodes
    @nodes ||= begin
      slots = @members + Array.new(@empty_seats)
      count = slots.size
      centre = SIZE / 2.0
      start = count == 2 ? Math::PI : -Math::PI / 2
      slots.each_with_index.map do |member, i|
        angle = start + (i * 2 * Math::PI / count)
        radius = count == 1 ? 0 : RADIUS
        Node.new(member: member, x: (centre + (radius * Math.cos(angle))).round(1),
                 y: (centre + (radius * Math.sin(angle))).round(1), state: member ? member.state : :empty)
      end
    end
  end

  # Cropped to the nodes so a two-member line is not drawn in a mostly empty square. The side
  # padding leaves room for usernames wider than the node.
  def view_box
    xs = nodes.map(&:x)
    ys = nodes.map(&:y)
    left = xs.min - LABEL_HALF_WIDTH
    top = ys.min - NODE - 10
    labelled = nodes.any? { |n| !n.empty? && n.y == ys.max }
    bottom = ys.max + NODE + (labelled ? 42 : 10)
    [ left, top, xs.max - xs.min + (2 * LABEL_HALF_WIDTH), bottom - top ].join(" ")
  end

  def edges
    return [] if nodes.size < 2
    return [ [ nodes[0], nodes[1] ] ] if nodes.size == 2

    nodes.each_with_index.map { |node, i| [ node, nodes[(i + 1) % nodes.size] ] }
  end

  def edge_state(a, b) = RANK.fetch(a.state, 0) <= RANK.fetch(b.state, 0) ? a.state : b.state

  def closed? = nodes.any? && nodes.all? { |n| n.state == :gold }

  def summary
    filled = nodes.reject(&:empty?)
    gold = filled.count { |n| n.state == :gold }
    blue = filled.count { |n| n.state == :blue }
    parts = []
    parts << "#{gold} gold" if gold.positive?
    parts << "#{blue} blue" if blue.positive?
    parts << "#{filled.size - gold - blue} still short" if filled.size - gold - blue > 0
    parts << helpers.pluralize(@empty_seats, "empty seat") if @empty_seats.positive?
    "The ring: #{helpers.pluralize(filled.size, 'member')}, #{parts.to_sentence}."
  end

  def hours_line(member) = helpers.circuit_hours_line(member, @threshold_hours)

  def node_radius = NODE
end
