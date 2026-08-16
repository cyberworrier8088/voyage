# frozen_string_literal: true

# What other people have been doing lately.
#
# The one component in the app with a real risk attached: a noticeboard is only worth
# looking at when it is busy, and the temptation on an empty program is to seed
# it. Nothing here fabricates a participant, a submission or an act. Until real
# people do real things the noticeboard says so plainly, and that sentence is the
# whole component in the state the app is actually in today.
#
# It reads the `LedgerEntry` ledger rather than `ProjectEvent`, because the ledger is
# already the record of things worth mentioning: an edit to a description is a
# trail entry and nobody else needs to hear about it.
class NoticeboardComponent < Ui::BaseComponent
  LIMIT = 6

  # Acts that are somebody's own doing and are interesting to a stranger.
  # `granted` is absent: an admin's decision is between them and the person
  # they gave it to, and putting it on a public feed invites everybody else to
  # work out why they did not get one.
  PUBLIC_KINDS = %w[shipped reshipped approved devlogged onboarding_completed].freeze

  # Said from the outside, in the third person, and without a number. The
  # amount somebody earned is on their own sheet; the noticeboard is about what
  # happened, not what it paid.
  SENTENCES = {
    "shipped" => "shipped something",
    "approved" => "had a submission approved",
    "devlogged" => "wrote a devlog that counted",
    "reshipped" => "sent a submission back in",
    "onboarding_completed" => "joined"
  }.freeze

  def initialize(**options)
    @options = options
  end

  private

  def entries
    @entries ||= LedgerEntry.includes(:user).where(kind: PUBLIC_KINDS).newest_first.limit(LIMIT).to_a
  end

  def sentence(entry) = SENTENCES.fetch(entry.kind, "did something")

  def wrapper_attrs = merge_attrs("card noticeboard", @options)
end
