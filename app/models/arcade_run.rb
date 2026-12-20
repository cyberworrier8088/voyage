# frozen_string_literal: true

class ArcadeRun < ApplicationRecord
  belongs_to :user

  validates :game, inclusion: { in: ->(_) { Arcade::GAMES.keys } }
  validate :variant_belongs_to_game
  validates :score, :moves, :duration_ms, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :won, inclusion: { in: [ true, false ] }

  # The best run of each game and variant, in Arcade::GAMES order. Where a lower score is better,
  # only won runs count, since an abandoned run would otherwise hold the record.
  def self.records_for(user)
    runs = where(user: user)
    lower = runs.where(game: Arcade.keys_where(:lower), won: true).order(:game, :variant, :score, :created_at, :id)
    higher = runs.where(game: Arcade.keys_where(:higher)).order(:game, :variant, score: :desc, created_at: :asc, id: :asc)
    [ lower, higher ].flat_map { |scope| scope.select("DISTINCT ON (game, variant) arcade_runs.*").to_a }
                     .sort_by { |run| [ Arcade::GAMES.keys.index(run.game), run.variant.to_s ] }
  end

  LIGHTS_OUTCOMES_KEY = "arcade_runs/lights_outcomes"

  after_create_commit { Rails.cache.delete(LIGHTS_OUTCOMES_KEY) if outcome }
  after_create_commit -> { Campaigns::Progress.record!(user: user, kind: CampaignStep::ARCADE_KINDS, subject: self) }

  # How many Harbor Lights boards every player together has finished lit and finished dark.
  def self.lights_outcomes
    Rails.cache.fetch(LIGHTS_OUTCOMES_KEY, expires_in: 1.minute) do
      where(game: "lights", won: true).group(:outcome).count.slice("lit", "dark")
    end
  end

  private

  def variant_belongs_to_game
    errors.add(:variant, :inclusion) if Arcade.game(game) && !Arcade.variant?(game, variant)
  end
end
