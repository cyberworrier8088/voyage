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
    { class: "outcome card card-corners p-5 sm:p-6",
      data: { controller: "outcome",
              outcome_tier_value: celebrate ? tier : 0,
              outcome_once_value: key } }
  end

  # Not `card-warning` for rejections — ember alone reads as "locked" or
  # "taken down" elsewhere in the app, which is the wrong signal here.
  def crest_classes
    base = "flex h-8 w-8 shrink-0 items-center justify-center chip text-base"

    case tone
    when :verdant then "#{base} bg-verdant-700/30 text-verdant-300 border-verdant-500/45"
    when :ember   then "#{base} bg-ember-700/30 text-ember-300 border-ember-500/45"
    else "#{base} bg-brass-700/25 text-brass-400 border-brass-600/50"
    end
  end

  def meter_label = rung.next_rank ? "#{coins_total} coins, #{rung.to_go} to #{rung.next_rank.last}" : "#{coins_total} coins"
end
