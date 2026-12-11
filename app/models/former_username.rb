# frozen_string_literal: true

# One per user: the name before the latest rename, so /@old-name redirects until another member takes it.
class FormerUsername < ApplicationRecord
  belongs_to :user

  validates :username, presence: true, uniqueness: true

  def readonly? = persisted?
end
