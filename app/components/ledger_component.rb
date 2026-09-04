# frozen_string_literal: true

# A short list of what caused each gain, newest first.
# Same rendering shape as Ui::TimelineComponent: one row per entry, no per-kind branches.
class LedgerComponent < Ui::BaseComponent
  STYLE = {
    "onboarding_completed" => { glyph: "✦", tone: :brass, text: "Finished onboarding" },
    "first_project_created" => { glyph: "✎", tone: :arcane, text: "Started your first submission" },
    "shipped" => { glyph: "⚑", tone: :brass, text: "Shipped" },
    "reshipped" => { glyph: "↺", tone: :verdant, text: "Reworked a submission and shipped it again" },
    "approved" => { glyph: "✔", tone: :verdant, text: "A reviewer approved your work" },
    "devlogged" => { glyph: "✎", tone: :arcane, text: "A devlog was approved" },
    "granted" => { glyph: "✚", tone: :brass, text: "Granted" },
    "high_quality" => { glyph: "◆", tone: :arcane, text: "A reviewer called your work high quality" },
    "campaign_completed" => { glyph: "★", tone: :brass, text: "Beat a campaign" },
    "approval_reversed" => { glyph: "⊘", tone: :ember, text: "An approval was reverted" },
    "quality_reversed" => { glyph: "⊘", tone: :ember, text: "A quality bonus was reverted" },
    "devlog_reversed" => { glyph: "⊘", tone: :ember, text: "A devlog payout was reverted" }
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

  # A manual grant's reason replaces the generic sentence rather than annotating it.
  def headline(entry)
    return entry.reason if entry.granted? && entry.reason.present?

    style(entry)[:text]
  end

  def source_label(entry)
    case entry.source
    when Project, Campaign then entry.source.title
    end
  end

  def glyph_classes(tone)
    base = "flex h-7 w-7 shrink-0 items-center justify-center chip text-sm"

    case tone
    when :brass   then "#{base} bg-brass-700/25 text-brass-400 border-brass-600/50"
    when :verdant then "#{base} bg-verdant-700/30 text-verdant-300 border-verdant-500/45"
    when :arcane  then "#{base} bg-arcane-700/30 text-arcane-300 border-arcane-500/45"
    when :ember   then "#{base} bg-ember-700/30 text-ember-300 border-ember-500/45"
    else "#{base} bg-night-700/70 text-parchment-300 border-night-400/50"
    end
  end
end
