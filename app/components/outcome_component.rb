# frozen_string_literal: true

# Submission-review-outcome card. All content is in the DOM on first paint;
# the animated sequence is purely a CSS/JS layer over it, so no-JS, no-CSS,
# and reduced-motion visitors all see the same content, just without timing.
# Beat order: reviewer's words, then coins earned, then rank/badge last (so
# it doesn't overshadow a "rejected" verdict).
class OutcomeComponent < Ui::BaseComponent
  # `celebrate:` gates the full card (coins/meter/reveal) to the one visit
  # that has news; later visits show only the status strip and history.
  def initialize(project:, celebrate: true)
    @project = project
    @celebrate = celebrate
  end

  def render? = outcome.present?

  private

  attr_reader :project, :celebrate

  def outcome = @outcome ||= Outcome.for(project)

  delegate :tier, :glyph, :tone, :headline, :line, :key, :verdict_words,
           :coins, :paid?, :coins_total, :rank, :ranked_up?,
           :badges, :reveal?, :rung, :summary, to: :outcome

  def wrapper_attrs
    { class: "outcome plate plate__body",
      data: { controller: "outcome",
              outcome_tier_value: celebrate ? tier : 0,
              outcome_once_value: key } }
  end

  CREST_ICONS = { "⚑" => :flag, "✔" => :check, "↺" => :arrow_path }.freeze

  def crest_icon = CREST_ICONS.fetch(glyph, :star)

  def crest_classes
    tone_class = { green: "outcome__crest--green", red: "outcome__crest--red" }.fetch(tone, "outcome__crest--gold")
    "outcome__crest #{tone_class}"
  end

  def meter_label = rung.next_rank ? "#{coins_total} coins, #{rung.to_go} to #{rung.next_rank.last}" : "#{coins_total} coins"
end
