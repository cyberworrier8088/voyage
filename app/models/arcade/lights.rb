# frozen_string_literal: true

module Arcade
  # Harbor Lights. app/javascript/arcade/lights.js runs the same rules in the browser. A board is finished
  # when every lantern is lit or every lantern is dark, and a run is saved only when its taps finish it.
  # The opening draws are the scramble's taps, which give the solution away, so the browser gets the board
  # instead of the draws.
  class Lights
    MIN_MOVE_MS = 300
    SIZES = {
      "small" => { rows: [ 4, 5, 6, 5, 4 ], extra: 3, least: 4, gap: 0 },
      "large" => { rows: [ 5, 6, 7, 8, 7, 6, 5 ], extra: 2, least: 9, gap: 1 }
    }.freeze

    Board = Data.define(:rows, :lit, :par, :dark_par) do
      def lit? = lit.all? { |row| row.all? }

      def dark? = lit.all? { |row| row.none? }

      def finished? = lit? || dark?

      def outcome = lit? ? "lit" : ("dark" if dark?)

      def outcome_par = lit? ? par : dark_par

      def flip(row, col)
        flipped = lit.map(&:dup)
        Lights.neighbours(rows, row, col).each { |r, c| flipped[r][c] = !flipped[r][c] }
        with(lit: flipped)
      end

      def tappable?(move)
        move.is_a?(Array) && move.size == 2 && move.all?(Integer) &&
          move[0].between?(0, rows.size - 1) && move[1].between?(0, rows[move[0]] - 1)
      end
    end

    def self.neighbours(rows, row, col)
      cells = [ [ row, col ], [ row, col - 1 ], [ row, col + 1 ] ]
      [ row - 1, row + 1 ].each do |other|
        next unless other.between?(0, rows.size - 1)

        shift = rows[other] > rows[row] ? 0 : -1
        cells << [ other, col + shift ] << [ other, col + shift + 1 ]
      end
      cells.select { |r, c| c.between?(0, rows[r] - 1) }
    end

    # A tap set is an integer with one bit per lantern, in reading order. `flip_all` is the smallest set
    # that flips every lantern. Each set in `idle` changes no lantern, so a board's solutions are any one
    # of them combined with each idle set. Both come from eliminating the taps' effects over GF(2).
    def self.tap_sets(variant)
      (@tap_sets ||= {})[variant] ||= begin
        rows = SIZES.fetch(variant)[:rows]
        cells = rows.each_with_index.flat_map { |length, row| Array.new(length) { [ row, it ] } }
        index = cells.each_with_index.to_h
        pivots = {}
        idle = [ 0 ]
        cells.each_with_index do |(row, col), bit|
          effect = neighbours(rows, row, col).sum { 1 << index.fetch(it) }
          taps = 1 << bit
          while effect.positive? && (pivot = pivots[effect.bit_length])
            effect ^= pivot[0]
            taps ^= pivot[1]
          end
          effect.zero? ? idle.concat(idle.map { it ^ taps }) : pivots[effect.bit_length] = [ effect, taps ]
        end
        effect = (1 << cells.size) - 1
        flip_all = 0
        while effect.positive?
          pivot = pivots.fetch(effect.bit_length)
          effect ^= pivot[0]
          flip_all ^= pivot[1]
        end
        { cells: cells, idle: idle, flip_all: shortest(flip_all, idle) }
      end
    end

    def self.shortest(taps, idle) = idle.map { taps ^ it }.min_by { it.digits(2).sum }

    # The scramble taps half of `flip_all`, which leaves the board as far from all lit as from all dark,
    # then a few lanterns anywhere. More taps follow while either outcome is fewer than `least` taps away
    # or the two pars differ by more than `gap`. On the large board the two pars always differ by an odd number.
    def self.opening(draws, variant)
      size = SIZES.fetch(variant)
      cells, idle, flip_all = tap_sets(variant).values_at(:cells, :idle, :flip_all)
      flippers = cells.each_index.select { flip_all[it] == 1 }
      half = flippers.size / 2 + (flippers.size.odd? ? draws.below(2) : 0)
      taps = 0
      half.times { taps |= 1 << flippers.delete_at(draws.below(flippers.size)) }
      extra = 0
      pars = nil
      until extra >= size[:extra] && pars.min >= size[:least] && (pars[0] - pars[1]).abs <= size[:gap]
        taps ^= 1 << draws.below(cells.size)
        extra += 1
        pars = [ taps, taps ^ flip_all ].map { shortest(it, idle).digits(2).sum }
      end

      board = Board.new(rows: size[:rows], lit: size[:rows].map { Array.new(it, true) }, par: pars[0], dark_par: pars[1])
      cells.each_with_index.reduce(board) { |dealt, (cell, bit)| taps[bit] == 1 ? dealt.flip(*cell) : dealt }
    end

    def self.play(board, moves, tick: nil)
      return unless tick.nil?

      moves.reduce(board) do |current, move|
        return if current.finished? || !current.tappable?(move)

        current.flip(*move)
      end
    end

    def self.finish(board, moves) = board.finished? ? [ moves.size, true, board.outcome ] : nil
  end
end
