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
class LedgerComponent < Ui::BaseComponent
  # Glyph, tone and the sentence the row reads as. Dingbats to match the
  # timeline and the sidebar links.
  STYLE = {
    "onboarding_completed" => { glyph: "✦", tone: :brass, text: "Finished onboarding" },
    "first_project_created" => { glyph: "✎", tone: :arcane, text: "Started your first submission" },
    "shipped" => { glyph: "⚑", tone: :brass, text: "Shipped" },
    "reshipped" => { glyph: "↺", tone: :verdant, text: "Reworked a submission and shipped it again" },
    "approved" => { glyph: "✔", tone: :verdant, text: "A reviewer approved your work" },
    "devlogged" => { glyph: "✎", tone: :arcane, text: "A devlog was approved" },
    "granted" => { glyph: "✚", tone: :brass, text: "Granted" },
    "high_quality" => { glyph: "◆", tone: :arcane, text: "A reviewer called your work high quality" }
  }.freeze

  FALLBACK = { glyph: "·", tone: :neutral, text: "Something happened" }.freeze

  def initialize(entries:, empty_message: "Nothing has been earned yet.")
    @entries = entries
    @empty_message = empty_message
  end

  private

  attr_reader :empty_message

  def entries = @loaded ||= @entries.to_a

  def style(entry) = STYLE.fetch(entry.kind, FALLBACK)

  # A grant's reason is the substance of the row rather than a note about it,
  # because the participant is being told a person decided this, so it replaces the
  # generic sentence rather than sitting under it.
  def headline(entry)
    return entry.reason if entry.granted? && entry.reason.present?

    style(entry)[:text]
  end

  def source_label(entry)
    return unless entry.source.is_a?(Project)

    entry.source.title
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
end
