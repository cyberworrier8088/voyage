# frozen_string_literal: true

# A short list of what caused each gain, newest first.
#
# The whole reason standing is a ledger rather than a counter is that this list
# can exist: a number with no history behind it cannot answer "why is it 240",
# and a participant who cannot work out why a number moved has been given a
# number, not a reward.
#
# Same rendering shape as Ui::TimelineComponent, and for the same reason: one
# row per entry, one path through the template, no per-kind branches.
class AwardLedgerComponent < Ui::BaseComponent
  # Glyph, tone and the sentence the row reads as. Dingbats to match the
  # timeline and the rail keys.
  ENTRY = {
    "enlisted" => { glyph: "✦", tone: :brass, text: "Finished the way in" },
    "drafted" => { glyph: "✎", tone: :arcane, text: "Started your first submission" },
    "shipped" => { glyph: "⚑", tone: :brass, text: "Shipped" },
    "revised" => { glyph: "↺", tone: :verdant, text: "Took a submission back to work on" },
    "approved" => { glyph: "✔", tone: :verdant, text: "A reviewer approved your work" },
    "devlogged" => { glyph: "✎", tone: :arcane, text: "A devlog was checked and counted" },
    "answered" => { glyph: "✉", tone: :arcane, text: "Answered a reviewer" },
    "granted" => { glyph: "✚", tone: :brass, text: "Granted" }
  }.freeze

  FALLBACK = { glyph: "·", tone: :neutral, text: "Something happened" }.freeze

  def initialize(awards:, empty_message: "Nothing has been earned yet.")
    @awards = awards
    @empty_message = empty_message
  end

  private

  attr_reader :empty_message

  def awards = @loaded ||= @awards.to_a

  def entry(award) = ENTRY.fetch(award.kind, FALLBACK)

  # A grant's reason is the substance of the row rather than a note about it,
  # because the participant is being told a person decided this, so it replaces the
  # generic sentence rather than sitting under it.
  def headline(award)
    return award.reason if award.granted? && award.reason.present?

    entry(award)[:text]
  end

  def source_label(award)
    return unless award.source.is_a?(Project)

    award.source.title
  end

  def glyph_classes(tone)
    base = "flex h-7 w-7 shrink-0 items-center justify-center chip text-sm"

    case tone
    when :brass   then "#{base} bg-brass-700/25 text-brass-400 border-brass-600/50"
    when :verdant then "#{base} bg-verdant-700/30 text-verdant-300 border-verdant-500/45"
    when :arcane  then "#{base} bg-arcane-700/30 text-arcane-300 border-arcane-500/45"
    else "#{base} bg-night-700/70 text-parchment-300 border-night-400/50"
    end
  end

  def ability_label(award) = award.ability&.capitalize
end
