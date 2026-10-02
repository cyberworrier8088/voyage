# frozen_string_literal: true

class NoticeboardComponent < Ui::BaseComponent
  LIMIT = 16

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
    @entries ||= LedgerEntry.includes(:user).where(kind: PUBLIC_KINDS)
                               .joins(:user).merge(User.in_good_standing).newest_first.limit(LIMIT).to_a
  end

  def sentence(entry) = SENTENCES.fetch(entry.kind, "did something")
end
