# frozen_string_literal: true

class NoticeboardComponent < Ui::BaseComponent
  LIMIT = 16

  Entry = Data.define(:id, :user, :sentence, :at)

  # `granted` deliberately absent: an admin grant is between them and the recipient,
  # not for a public feed.
  PUBLIC_KINDS = %w[shipped reshipped approved devlogged onboarding_completed].freeze

  # No amount shown — earnings belong on the user's own sheet, not a public feed.
  SENTENCES = {
    "shipped" => "shipped something",
    "approved" => "had a submission approved",
    "devlogged" => "had a devlog approved",
    "reshipped" => "reshipped a project",
    "onboarding_completed" => "joined"
  }.freeze

  private

  def entries
    @entries ||= (ledger_entries + level_ups).sort_by { |entry| [ entry.at, entry.id ] }.reverse.first(LIMIT)
  end

  def ledger_entries
    LedgerEntry.includes(:user).where(kind: PUBLIC_KINDS)
               .joins(:user).merge(User.in_good_standing).newest_first.limit(LIMIT).map do |entry|
      Entry.new(id: entry.id, user: entry.user, sentence: SENTENCES.fetch(entry.kind, "did something"), at: entry.created_at)
    end
  end

  def level_ups
    LevelUp.recent(limit: LIMIT, users: User.in_good_standing).map do |row|
      Entry.new(id: row.id, user: row.user, sentence: "reached level #{row.level}", at: row.at)
    end
  end
end
