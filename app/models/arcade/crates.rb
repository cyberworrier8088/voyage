# frozen_string_literal: true

module Arcade
  # Replays a Crate Hold run from its draws. app/javascript/arcade/crates.js must deal, drop and clear
  # the same way, taking draws in the same order. A move is [tick, key], one tick per TICK_MS.
  class Crates
    WIDTH = 8
    HEIGHT = 16
    TICK_MS = 10
    ROWS_PER_SPEED = 8
    KEYS = %w[left right turn down drop].freeze
    # Held keys repeat every 50ms in crates_controller.js.
    MIN_MOVE_MS = 40

    PIECES = [
      { box: 3, cells: [ [ 0, 1 ], [ 1, 1 ], [ 2, 1 ] ] },
      { box: 2, cells: [ [ 0, 0 ], [ 0, 1 ], [ 1, 1 ] ] },
      { box: 4, cells: [ [ 0, 1 ], [ 1, 1 ], [ 2, 1 ], [ 3, 1 ] ] },
      { box: 2, cells: [ [ 0, 0 ], [ 1, 0 ], [ 0, 1 ], [ 1, 1 ] ] },
      { box: 3, cells: [ [ 1, 0 ], [ 0, 1 ], [ 1, 1 ], [ 2, 1 ] ] },
      { box: 3, cells: [ [ 1, 0 ], [ 2, 0 ], [ 0, 1 ], [ 1, 1 ] ] },
      { box: 3, cells: [ [ 0, 0 ], [ 1, 0 ], [ 1, 1 ], [ 2, 1 ] ] },
      { box: 3, cells: [ [ 0, 0 ], [ 0, 1 ], [ 1, 1 ], [ 2, 1 ] ] },
      { box: 3, cells: [ [ 2, 0 ], [ 0, 1 ], [ 1, 1 ], [ 2, 1 ] ] }
    ].freeze

    TURNS = PIECES.map do |piece|
      turns = [ piece[:cells] ]
      3.times { turns << turns.last.map { |x, y| [ piece[:box] - 1 - y, x ] } }
      turns
    end.freeze

    def self.shape(kind, turn) = TURNS[kind][turn % 4]

    def self.interval(rows) = [ 5, (80 * 0.8**(rows / ROWS_PER_SPEED)).round ].max

    def self.opening(draws, _variant) = new(draws)

    # Moves are applied at their ticks, then the pieces fall until `tick`.
    def self.play(game, moves, tick: nil)
      last = game.tick
      valid = moves.all? do |move|
        next false unless move.is_a?(Array) && move.size == 2 && move[0].is_a?(Integer) && KEYS.include?(move[1])
        next false if move[0] < last

        last = move[0]
        true
      end
      return unless valid && (tick.nil? || (tick.is_a?(Integer) && tick >= last))

      moves.each { |at, key| game.apply(at, key) }
      game.advance(tick) if tick
      game
    end

    # The pieces keep falling after the last move until the stack reaches the top.
    def self.finish(game, _moves)
      game.play_out
      [ game.rows, false ]
    end

    attr_reader :cells, :rows, :placed, :tick, :piece, :next_kind

    def initialize(draws)
      @draws = draws
      @cells = Array.new(WIDTH * HEIGHT, 0)
      @recent = []
      @rows = @placed = @tick = @due = 0
      @over = false
      @next_kind = deal
      spawn
    end

    def over? = @over

    def advance(to)
      return if @over || to <= @tick

      fall while !@over && @due <= to
      @tick = [ @tick, to ].max
    end

    def apply(tick, key)
      advance(tick)
      return if @over

      case key
      when "left" then shift(-1, 0)
      when "right" then shift(1, 0)
      when "turn" then turn
      when "down"
        if shift(0, 1)
          @due = @tick + self.class.interval(@rows)
        else
          lock
        end
      when "drop"
        nil while shift(0, 1)
        lock
      end
    end

    def play_out
      fall until @over
    end

    private

    def fall
      @tick = @due
      if shift(0, 1)
        @due = @tick + self.class.interval(@rows)
      else
        lock
      end
    end

    def fits?(kind, turn, x, y)
      self.class.shape(kind, turn).all? do |cx, cy|
        col = x + cx
        row = y + cy
        col.between?(0, WIDTH - 1) && row.between?(0, HEIGHT - 1) && @cells[row * WIDTH + col].zero?
      end
    end

    def shift(dx, dy)
      return false unless fits?(@piece[:kind], @piece[:turn], @piece[:x] + dx, @piece[:y] + dy)

      @piece[:x] += dx
      @piece[:y] += dy
      true
    end

    def turn
      following = (@piece[:turn] + 1) % 4
      [ 0, -1, 1 ].each do |dx|
        next unless fits?(@piece[:kind], following, @piece[:x] + dx, @piece[:y])

        @piece[:turn] = following
        @piece[:x] += dx
        return true
      end
      false
    end

    def lock
      self.class.shape(@piece[:kind], @piece[:turn]).each do |cx, cy|
        @cells[(@piece[:y] + cy) * WIDTH + @piece[:x] + cx] = @piece[:kind] + 1
      end
      full = (0...HEIGHT).select { |row| @cells[row * WIDTH, WIDTH].all?(&:positive?) }
      if full.any?
        kept = @cells.each_slice(WIDTH).reject.with_index { |_, row| full.include?(row) }.flatten
        @cells = Array.new(full.size * WIDTH, 0) + kept
        @rows += full.size
      end
      @placed += 1
      spawn
    end

    def spawn
      kind = @next_kind
      piece = PIECES[kind]
      @next_kind = deal
      @piece = { kind: kind, turn: 0, x: (WIDTH - piece[:box]) / 2, y: -piece[:cells].map(&:last).min }
      @due = @tick + self.class.interval(@rows)
      @over = true unless fits?(kind, 0, @piece[:x], @piece[:y])
    end

    # The same piece is never dealt three times in a row.
    def deal
      if @recent.size == 2 && @recent[0] == @recent[1]
        kind = @draws.below(PIECES.size - 1)
        kind += 1 if kind >= @recent[0]
      else
        kind = @draws.below(PIECES.size)
      end
      @recent = (@recent + [ kind ]).last(2)
      kind
    end
  end
end
