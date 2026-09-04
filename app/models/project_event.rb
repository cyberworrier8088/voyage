# frozen_string_literal: true

# One row per entry in a submission's review history, same shape for every
# kind, so the timeline has a single rendering path. An approval is 2 rows
# (participant-facing word + internal justification) rather than one row with
# two bodies, so a reader never has to ask which half they're allowed to see.
class ProjectEvent < ApplicationRecord
  belongs_to :project
  # Nullable: actor may be deleted, and some entries are system-generated.
  belongs_to :actor, class_name: "User", optional: true

  # Ordered as they read in the timeline, not by importance.
  enum :kind, {
    shipped: 0,      # shipped for the first time
    reshipped: 1,    # shipped again, after a rejection or an edit
    commented: 2,    # a reviewer or an admin said something
    rejected: 3,     # rejected, with the reason as the body
    approved: 4,     # accepted, with the word to the participant as the body
    justified: 5,    # the internal case for a decision
    edited: 6,       # fields changed, with the diff in `details`
    deleted: 7,      # taken down by an admin, with the reason as the body
    restored: 8,     # put back
    devlogged: 9,    # a devlog was validated, with its opening as the body
    flagged: 10,     # escalated to an admin, with the concern as the body
    unflagged: 11,   # put back in the standard queue by an admin
    hours: 12,       # the hours an approval covered, with the reasoning as the body
    reverted: 13,    # an admin took the approval back, with the reason as the body
    returned: 14     # sent back to the reviewer to fix, with the reason as the body
  }, validate: true

  # Named `shared`/`internal` (not `public`/`public?`) to avoid colliding
  # with Object#public.
  enum :visibility, { shared: 0, internal: 1 }, validate: true

  scope :shared, -> { where(visibility: :shared) }

  # Lets a DM link land on the specific entry, not the top of the history.
  def anchor = "event-#{id}"
  scope :oldest_first, -> { order(:created_at, :id) }

  validates :body, presence: true, if: :body_required?
  validates :body, length: { maximum: 5_000 }, allow_blank: true

  def readonly? = persisted?

  def decision? = approved? || rejected?

  private

  def body_required? = commented? || decision? || justified? || flagged? || hours? ||
                       reverted? || returned?
end
