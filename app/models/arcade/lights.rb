# frozen_string_literal: true

module Arcade
  # Harbor Lights. app/javascript/arcade/lights.js runs the same rules in the browser. A run is saved only
  # when its taps leave every lantern lit. The opening draws are the scramble's taps, which give the
  # solution away, so the browser gets the board instead of the draws.
  class Lights
    SIZES = {
      "small" => { rows: [ 4, 5, 6, 5, 4 ], taps: 7 },
      "large" => { rows: [ 5, 6, 7, 8, 7, 6, 5 ], taps: 11 }
    }.freeze

    Board = Data.define(:rows, :lit, :par) do
      def lit? = lit.all? { |row| row.all? }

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

    # Some tap sets cancel out, so taps keep coming until the board has a dark lantern.
    def self.opening(draws, variant)
      size = SIZES.fetch(variant)
      board = Board.new(rows: size[:rows], lit: size[:rows].map { Array.new(it, true) }, par: 0)
      odd = Set.new
      count = 0
      while count < size[:taps] || board.lit?
        row = draws.below(size[:rows].size)
        col = draws.below(size[:rows][row])
        board = board.flip(row, col)
        odd.add?([ row, col ]) || odd.delete([ row, col ])
        count += 1
      end
      board.with(par: odd.size)
    end

    def self.play(board, moves, tick: nil)
      return unless tick.nil?

      moves.reduce(board) do |current, move|
        return if current.lit? || !current.tappable?(move)

        current.flip(*move)
      end
    end

    def self.finish(board, moves) = board.lit? ? [ moves.size, true ] : nil
  end
end
