# frozen_string_literal: true

# The week drawn as a ring: members sit on a regular polygon (two make a line, three a triangle, up to a
# pentagon) and each edge takes the colour of the lesser of its two ends, so the ring only turns gold when everyone has.
class CircuitRingComponent < ViewComponent::Base
  SIZE = 360
  RADIUS = 122
  NODE = 32
  RANK = { grey: 0, blue: 1, gold: 2 }.freeze

  Node = Data.define(:member, :x, :y, :state)

  def initialize(members:, threshold_hours:)
    @members = members
    @threshold_hours = threshold_hours
  end

  def nodes
    @nodes ||= begin
      count = @members.size
      centre = SIZE / 2.0
      start = count == 2 ? Math::PI : -Math::PI / 2
      @members.each_with_index.map do |member, i|
        angle = start + (i * 2 * Math::PI / count)
        radius = count == 1 ? 0 : RADIUS
        Node.new(member: member, x: (centre + (radius * Math.cos(angle))).round(1),
                 y: (centre + (radius * Math.sin(angle))).round(1), state: member.state)
      end
    end
  end

  def edges
    return [] if nodes.size < 2
    return [ [ nodes[0], nodes[1] ] ] if nodes.size == 2

    nodes.each_with_index.map { |node, i| [ node, nodes[(i + 1) % nodes.size] ] }
  end

  def edge_state(a, b) = RANK.fetch(a.state, 0) <= RANK.fetch(b.state, 0) ? a.state : b.state

  def summary
    gold = nodes.count { |n| n.state == :gold }
    blue = nodes.count { |n| n.state == :blue }
    parts = []
    parts << "#{gold} gold" if gold.positive?
    parts << "#{blue} blue" if blue.positive?
    parts << "#{nodes.size - gold - blue} still short" if nodes.size - gold - blue > 0
    "The ring: #{nodes.size} #{'member'.pluralize(nodes.size)}, #{parts.to_sentence}."
  end

  def hours_line(member)
    return "#{member.approved_hours}h approved" if member.gold?

    "#{member.logged_hours}h of #{@threshold_hours}h"
  end

  def state_label(state)
    { gold: "Gold", blue: "Blue", grey: "Not yet", left: "Left" }.fetch(state)
  end

  def size = SIZE

  def node_radius = NODE
end
