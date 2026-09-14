# frozen_string_literal: true

module WorldMap
  STATES_PATH = Rails.root.join("app/assets/data/map_states.json")
  STATES = JSON.parse(File.read(STATES_PATH)).freeze

  WIDTH = 1648.0
  HEIGHT = 814.0
  ASPECT = WIDTH / HEIGHT
  VIEW_BOX = "0 0 #{WIDTH} #{HEIGHT}"

  def self.trail_points(region, count)
    polygon = region["polygons"].max_by(&:length)
    min_x, max_x = polygon.map(&:first).minmax
    min_y, max_y = polygon.map(&:last).minmax

    (0...count).map do |i|
      t = count == 1 ? 0.5 : 0.12 + 0.76 * i / (count - 1.0)
      x = min_x + (max_x - min_x) * t
      y = min_y + (max_y - min_y) * (0.5 + Math.sin(t * Math::PI * 2) * 0.16)
      [ x, pull_inside(polygon, x, y) ]
    end
  end

  def self.pull_inside(polygon, x, y)
    spans = scanline_spans(polygon, x)
    return y if spans.empty?

    top, bottom = spans.min_by { |a, b| y.between?(a, b) ? 0 : [ (a - y).abs, (b - y).abs ].min }
    margin = [ (bottom - top) * 0.2, 8.0 ].min
    return (top + bottom) / 2.0 if bottom - top < margin * 2

    y.clamp(top + margin, bottom - margin)
  end
  private_class_method :pull_inside

  def self.scanline_spans(polygon, x)
    crossings = polygon.each_index.filter_map do |i|
      (x1, y1), (x2, y2) = polygon[i], polygon[(i + 1) % polygon.length]
      next unless (x1 <= x && x < x2) || (x2 <= x && x < x1)

      y1 + (y2 - y1) * (x - x1) / (x2 - x1)
    end
    crossings.sort.each_slice(2).select { |pair| pair.length == 2 }
  end
  private_class_method :scanline_spans
end
