# frozen_string_literal: true

# A row exists only while the user is in that state, so `marked_at` is when they most recently entered it.
class WinBackMark < ApplicationRecord
  belongs_to :user

  validates :key, inclusion: { in: -> { WinBack::KEYS } }
end
