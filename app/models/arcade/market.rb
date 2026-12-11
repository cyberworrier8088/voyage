# frozen_string_literal: true

module Arcade
  # Replays a Market Swap run from its seed. app/javascript/arcade/market.js must deal, refill and score
  # the same way, drawing from the generator in the same order.
  class Market
    SIZE = 7
    CELLS = SIZE * SIZE
    KINDS = 5
    POINTS = 10
    MOVES_PER_STALL = 18
    FIRST_TARGET = 1_200
    TARGET_STEP = 300
    MIN_MOVE_MS = 300

    def self.target(stall) = FIRST_TARGET + TARGET_STEP * stall

    def self.verify(result)
      return if result.duration_ms < result.moves.size * MIN_MOVE_MS

      game = new(result.seed)
      result.moves.each do |move|
        return unless move.is_a?(Array) && move.size == 2 && move.all?(Integer) && game.swap(*move)
      end
      return unless game.over?

      result.with(score: game.score, won: game.stall.positive?)
    end

    attr_reader :board, :score, :stall, :stall_score, :moves_left

    def initialize(seed)
      @rng = Rng.new(seed)
      @board = deal
      @score = @stall = @stall_score = @stall_moves = 0
      @moves_left = MOVES_PER_STALL
    end

    def over? = @moves_left.zero?

    # Returns false, leaving the board as it was, when the swap is refused.
    def swap(from, to)
      return false if over? || !neighbours?(from, to)

      exchange(@board, from, to)
      if matches(@board).empty?
        exchange(@board, from, to)
        return false
      end

      chain = 1
      until (cleared = matches(@board)).empty?
        gained = POINTS * cleared.size * chain
        @score += gained
        @stall_score += gained
        cleared.each { |cell| @board[cell] = nil }
        collapse
        chain += 1
      end

      @stall_moves += 1
      @moves_left -= 1
      if @stall_score >= self.class.target(@stall)
        @stall += 1
        @stall_score = @stall_moves = 0
        @moves_left = MOVES_PER_STALL
      end
      @board = deal unless over? || movable?(@board)
      true
    end

    private

    def neighbours?(from, to)
      return false unless from.between?(0, CELLS - 1) && to.between?(0, CELLS - 1)

      (from - to).abs == SIZE || ((from - to).abs == 1 && from / SIZE == to / SIZE)
    end

    def exchange(board, from, to)
      board[from], board[to] = board[to], board[from]
    end

    def deal
      loop do
        board = []
        CELLS.times do |cell|
          row, col = cell.divmod(SIZE)
          kind = nil
          loop do
            kind = @rng.below(KINDS)
            break unless (col >= 2 && board[cell - 1] == kind && board[cell - 2] == kind) ||
                         (row >= 2 && board[cell - SIZE] == kind && board[cell - 2 * SIZE] == kind)
          end
          board << kind
        end
        return board if movable?(board)
      end
    end

    def matches(board)
      found = []
      SIZE.times do |line|
        found.concat(runs(board, Array.new(SIZE) { line * SIZE + it }))
        found.concat(runs(board, Array.new(SIZE) { it * SIZE + line }))
      end
      found.uniq
    end

    def runs(board, cells)
      found = []
      start = 0
      (1..SIZE).each do |i|
        next if i < SIZE && !board[cells[i]].nil? && board[cells[i]] == board[cells[start]]

        found.concat(cells[start...i]) if i - start >= 3 && !board[cells[start]].nil?
        start = i
      end
      found
    end

    def movable?(board)
      CELLS.times.any? do |cell|
        [ cell + 1, cell + SIZE ].any? do |other|
          next false unless neighbours?(cell, other)

          exchange(board, cell, other)
          found = matches(board).any?
          exchange(board, cell, other)
          found
        end
      end
    end

    # Tiles fall to the bottom of each column, then the gaps above are filled top to bottom, column by column.
    def collapse
      SIZE.times do |col|
        kept = (0...SIZE).map { |row| @board[row * SIZE + col] }.compact
        empty = SIZE - kept.size
        SIZE.times { |row| @board[row * SIZE + col] = row < empty ? @rng.below(KINDS) : kept[row - empty] }
      end
    end
  end
end
