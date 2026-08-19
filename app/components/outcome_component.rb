# frozen_string_literal: true

# The moment a submission lands, dealt out one beat at a time.
#
# Everything it shows is in the DOM from the first paint. The sequence is a
# visual arrangement laid over content that is already complete and already in
# reading order, which is what makes it safe: a browser with no JavaScript, a
# reader that ignores CSS, and anybody who has asked for less motion all get
# the same panel with the same words, minus the timing.
#
# The order of the beats is the order the news matters in, and it is not the
# order that flatters the site. The reviewer's words come first. What the act
# earned comes second. The rank or the badge comes last, because it is the part
# that is nice to have and the part that would be obscene to lead with when the
# verdict was "rejected".
class OutcomeComponent < Ui::BaseComponent
  # `celebrate:` is the one visit that has news on it. The verdict and the next
  # act stay on the page for good; the coins, the meter and the reveal are the
  # part that is worth exactly one arrival, and the controller decides which
  # render that is.
  def initialize(project:, celebrate: true, locked: false, **options)
    @project = project
    @celebrate = celebrate
    @locked = locked
    @options = options
  end

  def render? = outcome.present?

  private

  attr_reader :project, :celebrate, :locked

  def outcome = @outcome ||= Outcome.for(project)

  delegate :tier, :glyph, :tone, :headline, :line, :key, :verdict_words,
           :coins, :paid?, :coins_total, :rank, :ranked_up?,
           :badges, :reveal?, :next_rank, :rung_floor, :rung_span,
           :rung_progress, :to_go, :summary, to: :outcome

  def wrapper_attrs
    merge_attrs("outcome card card-corners p-5 sm:p-6", @options.merge(
      data: {
        controller: "outcome",
        outcome_tier_value: celebrate ? tier : 0,
        outcome_once_value: key
      }
    ))
  end

  # A rejection's card is not `card-warning`. Ember on its own is the colour
  # this app uses for locked and for taken-down, and wrapping "your work came
  # back" in it says the submission is broken rather than unfinished. The tone
  # is carried by one badge and one glyph, with the earned coins in verdant
  # right beside it.
  def crest_classes
    base = "flex h-8 w-8 shrink-0 items-center justify-center chip text-base"

    case tone
    when :verdant then "#{base} bg-verdant-700/30 text-verdant-300 border-verdant-500/45"
    when :ember   then "#{base} bg-ember-700/30 text-ember-300 border-ember-500/45"
    else "#{base} bg-brass-700/25 text-brass-400 border-brass-600/50"
    end
  end

  def meter_label = next_rank ? "#{coins_total} coins, #{to_go} to #{next_rank.last}" : "#{coins_total} coins"
end
