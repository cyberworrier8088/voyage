# frozen_string_literal: true

# Exactly one row ever exists: the `singleton` column is always 0 and carries a unique index, so a create race hits the database constraint instead of producing two sources of truth.
class Setting < ApplicationRecord
  SINGLETON = 0

  validates :singleton, inclusion: { in: [ SINGLETON ] }, uniqueness: true

  before_save :stamp_patch_notes, if: :patch_notes_changed?

  # Deliberately NOT cached on Current: the row is mutable config that gates submissions, and a stale in-process copy is worse than one SELECT per read.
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
