# frozen_string_literal: true

# The server picks each run's seed and seals it into the run token. On finish, the game's verifier in
# Arcade::GAMES checks the reported moves and score before the run is saved.
class ArcadeController < ApplicationController
  include SignedRunToken
  signed_run_token_salt "arcade"

  RUN_TTL = 2.hours
  MAX_MOVES = 10_000

  before_action { head :not_found unless fairgrounds? }
  throttle to: 30, within: 1.minute, only: :start, by: -> { current_user.id }, with: -> { head :too_many_requests }
  throttle to: 30, within: 1.minute, only: :finish, name: "arcade-finish", by: -> { current_user.id },
           with: -> { head :too_many_requests }

  def start
    game = params[:game].to_s
    variant = params[:variant].presence&.to_s
    return head :unprocessable_content unless Arcade.game(game) && Arcade.variant?(game, variant)

    seed = Arcade::Rng.new_seed
    token = issue(
      { "run_id" => SecureRandom.uuid, "user_id" => current_user.id, "game" => game, "variant" => variant,
        "seed" => seed, "started_at" => Time.current.to_f },
      purpose: :arcade, expires_in: RUN_TTL
    )
    render json: { token: token, seed: seed }
  end

  def finish
    run = read(params[:token], purpose: :arcade)
    return head :unprocessable_content if run.nil? || run["user_id"] != current_user.id

    moves, score, won = params[:moves], params[:score], params[:won]
    unless moves.is_a?(Array) && moves.size <= MAX_MOVES && score.is_a?(Integer) && [ true, false ].include?(won)
      return head :unprocessable_content
    end

    result = Arcade::GAMES.fetch(run["game"])[:verifier].verify(
      Arcade::Result.new(game: run["game"], variant: run["variant"], seed: run["seed"], moves: moves, score: score,
                         won: won, duration_ms: ((Time.current.to_f - run["started_at"]) * 1000).round)
    )
    return head :unprocessable_content unless result

    saved, shells = ArcadeRun.transaction do
      saved = current_user.arcade_runs.create!(
        run_id: run["run_id"], game: result.game, variant: result.variant, score: result.score,
        moves: result.moves.size, won: result.won, duration_ms: result.duration_ms
      )
      [ saved, silver_shells? ? ShellEntry.reward!(saved, Arcade.shells_for(result)) : nil ]
    end
    best = ArcadeRun.records_for(current_user).find { |record| record.game == saved.game && record.variant == saved.variant }
    body = { score: saved.score, won: saved.won, record: best&.id == saved.id,
             best: best && { score: best.score, moves: best.moves, won: best.won } }
    if shells
      body.merge!(shells: shells, shells_left_this_week: ShellEntry::WEEKLY_CAP - ShellEntry.earned_this_week(current_user))
    end
    render json: body
  rescue ActiveRecord::RecordNotUnique
    head :conflict
  end
end
