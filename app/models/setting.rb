# frozen_string_literal: true

# Program-wide configuration. Exactly one row ever exists: the `singleton`
# column is always 0 and carries a unique index, so a race that tries to
# create a second row hits the database constraint rather than quietly
# producing two sources of truth.
class Setting < ApplicationRecord
  SINGLETON = 0

  validates :singleton, inclusion: { in: [ SINGLETON ] }, uniqueness: true

  # The front gate shows a dot on the notice bell when the notes are newer than
  # what a visitor last opened, so the timestamp has to move when, and only
  # when, the text actually changes. Stamping it on every save would make the
  # dot reappear each time an admin touched an unrelated setting.
  before_save :stamp_patch_notes, if: :patch_notes_changed?

  # Deliberately NOT cached on Current: the row is mutable config that gates
  # submissions, and a second process reading yesterday's instance of row
  # "the truth" is worse than one SELECT per read.
  def self.current
    find_or_create_by!(singleton: SINGLETON)
  rescue ActiveRecord::RecordNotUnique
    # Lost a create race; the winner's row is there now.
    find_by!(singleton: SINGLETON)
  end

  def self.submissions_locked? = current.submissions_locked?

  def self.lock!(message = nil)
    current.update!(submissions_locked: true, locked_message: message.presence)
  end

  def self.unlock!
    current.update!(submissions_locked: false, locked_message: nil)
  end

  def default_locked_message
    locked_message.presence || "Submissions are closed for now. Check back when the next round opens."
  end

  def patch_notes? = patch_notes.present?

  private

  def stamp_patch_notes
    self.patch_notes_published_at = patch_notes? ? Time.current : nil
  end
end
