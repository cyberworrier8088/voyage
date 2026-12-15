# frozen_string_literal: true

class LedgerComponent < Ui::BaseComponent
  STYLE = {
    "onboarding_completed" => { glyph: "✦", tone: :gold, text: "Finished onboarding" },
    "first_project_created" => { glyph: "✎", tone: :grape, text: "Started your first project" },
    "shipped" => { glyph: "⚑", tone: :gold, text: "Shipped" },
    "reshipped" => { glyph: "↺", tone: :green, text: "Reworked a submission and shipped it again" },
    "approved" => { glyph: "✔", tone: :green, text: "A reviewer approved your work" },
    "devlogged" => { glyph: "✎", tone: :grape, text: "A devlog was approved" },
    "granted" => { glyph: "✚", tone: :gold, text: "Granted" },
    "high_quality" => { glyph: "◆", tone: :grape, text: "A reviewer called your work high quality" },
    "campaign_completed" => { glyph: "★", tone: :gold, text: "Beat a campaign" },
    "campaign_reversed" => { glyph: "⊘", tone: :red, text: "A campaign reward was reversed" },
    "approval_reversed" => { glyph: "⊘", tone: :red, text: "An approval was reversed" },
    "quality_reversed" => { glyph: "⊘", tone: :red, text: "A quality bonus was reversed" },
    "devlog_reversed" => { glyph: "⊘", tone: :red, text: "A devlog payout was reversed" },
    "slack_drop" => { glyph: "✚", tone: :gold, text: "Claimed a coin drop in Slack" },
    "rainbow_pot" => { glyph: "◈", tone: :gold, text: "Found the pot of gold at the end of a rainbow" },
    "weekly_quest" => { glyph: "☼", tone: :gold, text: "Finished a weekly quest" },
    "weekly_quest_reversed" => { glyph: "⊘", tone: :red, text: "A weekly quest payout was reversed" },
    "circuit_streak_bonus" => { glyph: "◆", tone: :grape, text: "Earned a gem for a circuit streak" },
    "circuit_streak_bonus_reversed" => { glyph: "⊘", tone: :red, text: "A circuit streak gem was reversed" }
  }.freeze

  FALLBACK = { glyph: "·", tone: :neutral, text: "Other activity" }.freeze

  def initialize(entries:, empty_message: "You haven't earned anything yet.")
    @entries = entries
    @empty_message = empty_message
  end

  private

  attr_reader :empty_message

  def entries = @loaded ||= @entries.to_a

  def style(entry) = STYLE.fetch(entry.kind, FALLBACK)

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
    class_names("timeline-entry__glyph", "chip", ("chip--#{tone}" unless tone == :neutral))
  end
end
