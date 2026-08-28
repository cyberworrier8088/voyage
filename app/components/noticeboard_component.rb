# frozen_string_literal: true

# Recent public activity feed. Nothing here is fabricated — an empty program
# just shows an empty state rather than seeding fake activity.
#
# Reads `LedgerEntry` rather than `ProjectEvent`: the ledger already holds
# only the things worth mentioning publicly.
class NoticeboardComponent < Ui::BaseComponent
  LIMIT = 6

  # `granted` deliberately absent: an admin grant is between them and the
  # recipient, not for a public feed.
  PUBLIC_KINDS = %w[shipped reshipped approved devlogged onboarding_completed].freeze

  # Third person, no number — amounts belong on the user's own sheet.
  SENTENCES = {
    "shipped" => "shipped something",
    "approved" => "had a submission approved",
    "devlogged" => "had a devlog approved",
    "reshipped" => "sent a submission back in",
    "onboarding_completed" => "joined"
  }.freeze

  private

  def entries
    @entries ||= LedgerEntry.includes(:user).where(kind: PUBLIC_KINDS).newest_first.limit(LIMIT).to_a
  end

  def sentence(entry) = SENTENCES.fetch(entry.kind, "did something")
end
