# frozen_string_literal: true

module WorldMap
  # The line a region's campaign trail follows when map_terrain.json has no hand-drawn "trail" for it.
  # It joins the two spots of walkable ground that are furthest apart on foot, keeps to the middle
  # of the ground between them, and runs west to east.
  module TrailRoute
    CELL = 8.0
    STEPS = [ [ 1, 0 ], [ -1, 0 ], [ 0, 1 ], [ 0, -1 ], [ 1, 1 ], [ 1, -1 ], [ -1, 1 ], [ -1, -1 ] ]
            .map { |dx, dy| [ dx, dy, Math.hypot(dx, dy) ] }.freeze
    # Route ends stay this many cells from the nearest edge where the ground is wide enough.
    END_CLEARANCE = 3
    EDGE_COST = 6.0

    def self.for(region)
      @routes ||= {}
      @routes[region["id"]] ||= build(WorldMap.terrain(region), region["polygons"].max_by(&:length))
    end

    def self.build(terrain, outline)
      grid = Grid.new(terrain, outline)
      seed = grid.open.max_by { |cell| grid.clearance[cell] }
      return grid.fallback unless seed

      limit = [ grid.clearance[seed], END_CLEARANCE ].min
      ends = grid.open.select { |cell| grid.clearance[cell] >= limit }
      from = furthest(grid, seed, ends)
      to = furthest(grid, from, ends)
      _, previous = grid.search(from) { |cell| 1 + EDGE_COST / grid.clearance[cell] }
      cells = [ to ]
      cells << previous[cells.last] while previous[cells.last]
      return grid.fallback if cells.size < 2

      route = thin(smooth(cells.map { |cell| grid.point(cell) }))
      route.first[0] > route.last[0] ? route.reverse : route
    end
    private_class_method :build

    def self.furthest(grid, from, candidates)
      distance, = grid.search(from) { 1 }
      candidates.select { |cell| distance[cell] }.max_by { |cell| distance[cell] }
    end
    private_class_method :furthest

    def self.smooth(points)
      3.times do
        points = points.each_index.map do |index|
          next points[index] if index.zero? || index == points.size - 1

          reach = [ 3, index, points.size - 1 - index ].min
          window = points[(index - reach)..(index + reach)]
          window.transpose.map { |values| values.sum / values.size }
        end
      end
      points
    end
    private_class_method :smooth

    def self.thin(points)
      kept = points.each_slice(3).map(&:first)
      kept << points.last unless kept.last.equal?(points.last)
      kept.map { |x, y| [ x.round(1), y.round(1) ] }
    end
    private_class_method :thin

    # The walkable ground inside the region's outline as square cells, with one row of closed cells around it.
    class Grid
      attr_reader :open, :clearance

      def initialize(terrain, outline)
        ground = terrain["walkable"]
        blocks = terrain["obstacles"].map { |obstacle| obstacle.fetch("footprint", obstacle["silhouette"]) }
        @min_x, @max_x = ground.map(&:first).minmax
        @min_y, @max_y = ground.map(&:last).minmax
        @width = ((@max_x - @min_x) / CELL).ceil + 2
        @height = ((@max_y - @min_y) / CELL).ceil + 2
        @free = Array.new(@width * @height, false)
        (1...(@width - 1)).each do |column|
          x = @min_x + (column - 0.5) * CELL
          inside = WorldMap.scanline_spans(ground, x)
          land = WorldMap.scanline_spans(outline, x)
          blocked = blocks.flat_map { |block| WorldMap.scanline_spans(block, x) }
          (1...(@height - 1)).each do |row|
            y = @min_y + (row - 0.5) * CELL
            covers = ->(spans) { spans.any? { |top, bottom| y.between?(top, bottom) } }
            @free[row * @width + column] = covers.(inside) && covers.(land) && !covers.(blocked)
          end
        end
        @open = @free.each_index.select { |cell| @free[cell] }
        @clearance = edge_distances
      end

      def point(cell)
        [ @min_x + (cell % @width - 0.5) * CELL, @min_y + (cell / @width - 0.5) * CELL ]
      end

      def fallback
        y = (@min_y + @max_y) / 2.0
        [ [ @min_x + (@max_x - @min_x) * 0.25, y ], [ @min_x + (@max_x - @min_x) * 0.75, y ] ]
      end

      # Cheapest walk from one cell to every cell it can reach. The block gives the cost of entering a cell.
      def search(from)
        cost = { from => 0.0 }
        previous = {}
        queue = [ [ 0.0, from ] ]
        until queue.empty?
          spent, cell = queue.shift
          next if spent > cost[cell]

          each_neighbour(cell) do |near, length|
            total = spent + length * yield(near)
            next if cost[near] && cost[near] <= total

            cost[near] = total
            previous[near] = cell
            queue.insert(queue.bsearch_index { |entry| entry[0] > total } || queue.size, [ total, near ])
          end
        end
        [ cost, previous ]
      end

      private

      def each_neighbour(cell)
        STEPS.each do |dx, dy, length|
          near = cell + dx + dy * @width
          yield near, length if @free[near]
        end
      end

      def edge_distances
        distance = Array.new(@free.size)
        queue = @free.each_index.reject { |cell| @free[cell] }
        queue.each { |cell| distance[cell] = 0 }
        until queue.empty?
          cell = queue.shift
          [ 1, -1, @width, -@width ].each do |offset|
            near = cell + offset
            next if near.negative? || near >= @free.size || distance[near]
            next if offset.abs == 1 && near / @width != cell / @width

            distance[near] = distance[cell] + 1
            queue << near
          end
        end
        distance
      end
    end
    private_constant :Grid
  end
end
