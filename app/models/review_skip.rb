# frozen_string_literal: true

class ReviewSkip < ApplicationRecord
  LENGTH = 3.hours

  belongs_to :user
  belongs_to :project

  scope :active, -> { where(skipped_until: Time.current..) }

  def self.skip!(user:, project:)
    upsert({ user_id: user.id, project_id: project.id, skipped_until: LENGTH.from_now },
           unique_by: %i[user_id project_id])
  end
end
