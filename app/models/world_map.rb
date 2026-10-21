# frozen_string_literal: true

module WorldMap
  STATES_PATH = Rails.root.join("app/assets/data/map_states.json")
  STATES = JSON.parse(File.read(STATES_PATH)).freeze
  # Per region: the ground the voyager can walk on, and the obstacles that block it and draw over it.
  TERRAIN = JSON.parse(File.read(Rails.root.join("app/assets/data/map_terrain.json"))).freeze

  FACINGS = %w[east southeast south southwest west northwest north northeast].freeze
  # Art exists for the west-facing side and three-quarter views; east-facing ones are mirrored.
  SPRITE_ART = {
    "south" => [ "south", false ], "north" => [ "north", false ],
    "west" => [ "west", false ], "east" => [ "west", true ],
    "southwest" => [ "southwest", false ], "southeast" => [ "southwest", true ],
    "northwest" => [ "northwest", false ], "northeast" => [ "northwest", true ]
  }.freeze

  WIDTH = 1600.0
  HEIGHT = 1200.0
  ASPECT = WIDTH / HEIGHT
  VIEW_BOX = "0 0 #{WIDTH.to_i} #{HEIGHT.to_i}"
  # Water past each map edge, matching SHORE_PAD in water_controller.js and the islets.svg view box.
  PAD = 240

  # Files in public/ keep their URL when replaced; the digest param makes browsers refetch.
  def self.versioned(path)
    @versioned ||= {}
    @versioned[path] ||= "#{path}?v=#{Digest::MD5.file(Rails.public_path.join(path.delete_prefix("/"))).hexdigest[0, 8]}"
  end

  HOME_ART = { "href" => "/map3/home.webp", "x" => 583.73, "y" => 326.13,
               "width" => 320.27, "height" => 294.67, "layer" => 3 }.freeze

  # The jetty islet in public/map3/fishing-islet.svg, framed with room on its left for the reel.
  FISHING_FRAME = "-180 768 640 480"
  FISHING_BOUNDS = "140 927 374 1090"

  # The islet in public/map3/tbh-islet.svg, framed tightly so the creature on it is a big click
  # target, with room on the left for the panel.
  TBH_FRAME = "-231 60 400 300"
  TBH_BOUNDS = "-126 188 114 279"
  TBH_ART = { x: -21, y: 176, width: 71, height: 72 }.freeze

  # The art pieces overlap, so they are drawn back to front; a region later in the list also wins clicks on the overlap.
  def self.layers
    (STATES.map { |state| [ state["art"], state ] } + [ [ HOME_ART, nil ] ]).sort_by { |art, _| art["layer"] }
  end

  def self.center(region)
    center_of(region["polygons"].max_by(&:length))
  end

  def self.terrain(region)
    TERRAIN.fetch(region["id"].to_s)
  end

  def self.start_point(region)
    center_of(terrain(region)["walkable"])
  end

  def self.facing(from, to)
    angle = Math.atan2(to[1] - from[1], to[0] - from[0])
    FACINGS[(angle / (Math::PI / 4)).round % 8]
  end

  def self.center_of(polygon)
    min_x, max_x = polygon.map(&:first).minmax
    min_y, max_y = polygon.map(&:last).minmax
    x = (min_x + max_x) / 2.0
    [ x, pull_inside(polygon, x, (min_y + max_y) / 2.0) ]
  end
  private_class_method :center_of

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
