# frozen_string_literal: true

# One entry in a submission's paper trail.
#
# Every kind of entry is one row with the same shape — who, when, what kind,
# optionally what they said — so the timeline has a single rendering path
# instead of one per kind. An approval is two rows (the word to the
# participant, then the internal justification) rather than one row with two
# bodies, for the same reason: a reader of this table never has to ask which
# half of a row they are allowed to see.
class ProjectEvent < ApplicationRecord
  belongs_to :project
  # Nullable: the actor may have been deleted, and a few entries are the
  # system's rather than a person's.
  belongs_to :actor, class_name: "User", optional: true

  # Ordered as they read in the timeline, not by importance.
  enum :kind, {
    shipped: 0,      # handed in for the first time
    reshipped: 1,    # handed in again, after a rejection or an edit
    commented: 2,    # a reviewer or an admin said something
    rejected: 3,     # sent back, with the reason as the body
    approved: 4,     # accepted, with the word to the participant as the body
    justified: 5,    # the internal case for a decision
    edited: 6        # fields changed, with the diff in `details`
  }, validate: true

  # `public` is a Ruby keyword and `public?` would collide with Object#public,
  # hence the longer name. Worth the awkwardness: this is the field that
  # decides what a participant is allowed to read about their own submission.
  enum :visibility, { shared: 0, internal: 1 }, validate: true

  # Entries a participant may see. Everything else exists for reviewers.
  scope :shared, -> { where(visibility: :shared) }
  scope :oldest_first, -> { order(:created_at, :id) }

  # A decision has to say something, and a comment with no text is a
  # keystroke, not a comment. Ships and edits carry no body at all: what
  # happened is the entry.
  validates :body, presence: true, if: :body_required?
  validates :body, length: { maximum: 5_000 }, allow_blank: true

  # Immutable once written. Correcting the record means adding to it.
  def readonly? = persisted?

  # Ships are the participant's own doing and read as one thing in the
  # timeline; the queue and the copy care which was the first.
  def ship? = shipped? || reshipped?

  def decision? = approved? || rejected?

  private

  def body_required? = commented? || decision? || justified?
end
