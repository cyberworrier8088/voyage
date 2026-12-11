# frozen_string_literal: true

module Arcade
  # Refuses a run that ended faster than its moves could be played, or whose score is out of reach of
  # the moves played. Games that replay their moves on the server use their own verifier instead.
  class Plausible
    def initialize(min_move_ms:, max_score_per_move:, min_score_per_move: 0)
      @min_move_ms = min_move_ms
      @score_per_move = min_score_per_move..max_score_per_move
    end

    def verify(result)
      moves = result.moves.size
      return if result.duration_ms < moves * @min_move_ms
      return if result.won && moves.zero?
      return unless result.score.between?(@score_per_move.begin * moves, @score_per_move.end * moves)

      result
    end
  end
end
