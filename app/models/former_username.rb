# frozen_string_literal: true

# Written on every rename, never deleted: keeps /u/old-name redirecting to
# the current profile, and blocks the old name from being reused by someone
# else.
class FormerUsername < ApplicationRecord
  belongs_to :user

  validates :username, presence: true, uniqueness: true

  # Same reasoning as the ledger: this is a record of something that happened.
  def readonly? = persisted?
end
