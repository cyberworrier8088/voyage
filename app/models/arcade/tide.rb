# frozen_string_literal: true

module Arcade
  # Replays a Tide Pop run from its seed. app/javascript/arcade/tide.js must trace, pop and deal the same
  # way, with the floating-point steps in the same order, so each shot stops in the same cell.
  # A move is the shot's angle in tenths of a degree.
  class Tide
    KINDS = 5
    COLUMNS = 9
    LINE_ROW = 12
    START_ROWS = 5
    SHOTS_PER_DROP = 6
    MIN_ANGLE = 100
    MAX_ANGLE = 1700
    POP_SCORE = 10
    FALL_SCORE = 20
    ROW_HEIGHT = Math.sqrt(3)
    STEP = 0.05
    CONTACT = 1.8
    MAX_STEPS = 20_000
    WIDTH = COLUMNS * 2
    LINE_Y = 2 + (LINE_ROW - 1) * ROW_HEIGHT
    SHOOTER_X = WIDTH / 2.0
    SHOOTER_Y = LINE_Y + 3
    MIN_MOVE_MS = 400

    def self.row_length(row) = row.odd? ? COLUMNS - 1 : COLUMNS

    def self.verify(result)
      return unless result.moves.all? { |move| move.is_a?(Integer) && move.between?(MIN_ANGLE, MAX_ANGLE) }
      return if result.duration_ms < result.moves.size * MIN_MOVE_MS

      game = new(result.seed)
      result.moves.each do |angle|
        return if game.over? || !game.shoot(angle)
      end
      return unless game.over?

      result.with(score: game.score, won: game.over == :won)
    end

    attr_reader :grid, :score, :removed, :shots, :drops, :over, :current, :following

    def initialize(seed)
      @rng = Rng.new(seed)
      @grid = (0..LINE_ROW).map { |row| Array.new(self.class.row_length(row)) { row < START_ROWS ? @rng.below(KINDS) : nil } }
      @drops = @shots = @score = @removed = 0
      @over = nil
      @current = deal
      @following = deal
    end

    def over? = !@over.nil?

    # Returns false, leaving the board as it was, when no cell is left for the bubble.
    def shoot(angle)
      row, column = trace(angle)
      return false if row.nil?

      kind = @current
      @grid[row][column] = kind
      @shots += 1

      group = connected(row, column) { it == kind }
      popped = group.size >= 3 ? group : []
      popped.each { |r, c| @grid[r][c] = nil }
      fallen = popped.any? ? unattached : []
      fallen.each { |r, c| @grid[r][c] = nil }
      @score += popped.size * POP_SCORE + fallen.size * FALL_SCORE
      @removed += popped.size + fallen.size

      if kinds_on_board.empty?
        @over = :won
        @current = @following = nil
      else
        @drops += 1 if (@shots % SHOTS_PER_DROP).zero?
        @over = :lost if filled.any? { |r, _| r + @drops >= LINE_ROW }
        @current = kinds_on_board.include?(@following) ? @following : deal
        @following = deal
      end
      true
    end

    private

    def center(row, column) = [ 1 + column * 2 + row % 2, (row + @drops) * ROW_HEIGHT + 1 ]

    # Follows the shot from the shooter, off the side walls, until it touches a bubble or the ceiling.
    def trace(angle)
      radians = (angle / 10.0) * (Math::PI / 180)
      dx = Math.cos(radians) * STEP
      dy = -Math.sin(radians) * STEP
      x = SHOOTER_X
      y = SHOOTER_Y
      bubbles = filled.map { |r, c| center(r, c) }
      top = @drops * ROW_HEIGHT + 1
      reach = CONTACT * CONTACT
      MAX_STEPS.times do
        x += dx
        y += dy
        if x < 1 || x > WIDTH - 1
          x = x < 1 ? 2 - x : 2 * (WIDTH - 1) - x
          dx = -dx
        end
        break if y <= top || bubbles.any? { |bx, by| (bx - x) * (bx - x) + (by - y) * (by - y) < reach }
      end
      nearest_empty(x, y)
    end

    def nearest_empty(x, y)
      best = nil
      @grid.each_with_index do |cells, row|
        next if row + @drops > LINE_ROW

        cells.each_with_index do |kind, column|
          next unless kind.nil?

          cx, cy = center(row, column)
          distance = (cx - x) * (cx - x) + (cy - y) * (cy - y)
          best = [ row, column, distance ] if best.nil? || distance < best[2]
        end
      end
      best&.first(2)
    end

    def filled
      @grid.each_with_index.flat_map { |cells, row| cells.each_index.filter_map { |column| [ row, column ] unless cells[column].nil? } }
    end

    def kinds_on_board = filled.map { |r, c| @grid[r][c] }.uniq.sort

    def deal
      kinds = kinds_on_board
      kinds.empty? ? nil : kinds[@rng.below(kinds.size)]
    end

    def neighbours(row, column)
      shift = row % 2
      [
        [ row, column - 1 ], [ row, column + 1 ],
        [ row - 1, column - 1 + shift ], [ row - 1, column + shift ],
        [ row + 1, column - 1 + shift ], [ row + 1, column + shift ]
      ].select { |r, c| r.between?(0, LINE_ROW) && c.between?(0, self.class.row_length(r) - 1) }
    end

    def connected(row, column)
      seen = Set[[ row, column ]]
      queue = [ [ row, column ] ]
      found = []
      until queue.empty?
        cell = queue.shift
        found << cell
        neighbours(*cell).each do |r, c|
          kind = @grid[r][c]
          next if seen.include?([ r, c ]) || kind.nil? || !yield(kind)

          seen << [ r, c ]
          queue << [ r, c ]
        end
      end
      found
    end

    def unattached
      attached = Set.new
      @grid[0].each_with_index do |kind, column|
        next if kind.nil? || attached.include?([ 0, column ])

        attached.merge(connected(0, column) { true })
      end
      filled.reject { attached.include?(it) }
    end
  end
end
