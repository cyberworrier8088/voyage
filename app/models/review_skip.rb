# frozen_string_literal: true

# No longer written; kept until the review_skips table is dropped.
class ReviewSkip < ApplicationRecord
  belongs_to :user
  belongs_to :project
end
