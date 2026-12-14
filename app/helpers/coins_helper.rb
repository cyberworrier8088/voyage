# frozen_string_literal: true

module CoinsHelper
  LEDGER_LABELS = {
    "onboarding_completed" => "Finished onboarding",
    "first_project_created" => "Started your first project",
    "shipped" => "Shipped a project",
    "reshipped" => "Reshipped a project",
    "approved" => "Project approved",
    "devlogged" => "Devlog paid",
    "high_quality" => "High-quality bonus",
    "campaign_completed" => "Campaign completed",
    "campaign_reversed" => "Campaign reward reversed",
    "campaign_step_completed" => "Campaign step completed",
    "approval_reversed" => "Approval reversed",
    "quality_reversed" => "High-quality bonus reversed",
    "devlog_reversed" => "Devlog payment reversed",
    "slack_drop" => "Slack drop",
    "circuit_completed" => "Circuit week completed",
    "circuit_reversed" => "Circuit reward reversed",
    "circuit_streak_bonus" => "Circuit streak gem",
    "circuit_streak_bonus_reversed" => "Streak gem reversed",
    "rainbow_pot" => "Rainbow pot",
    "weekly_quest" => "Weekly quest",
    "weekly_quest_reversed" => "Weekly quest reversed"
  }.freeze

  def ledger_label(entry)
    return entry.coins.negative? ? "Balance adjusted" : "Coins granted" if entry.granted?

    LEDGER_LABELS.fetch(entry.kind, entry.kind.humanize)
  end

  def ledger_project(entry)
    project = entry.source.is_a?(Devlog) ? entry.source.project : entry.source
    project if project.is_a?(Project) && !project.deleted?
  end

  def signed_amount(amount, noun)
    return if amount.zero?

    "#{amount.negative? ? '−' : '+'}#{number_with_delimiter(amount.abs)} #{noun.pluralize(amount.abs)}"
  end
end
