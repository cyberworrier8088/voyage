# frozen_string_literal: true

# A reviewer or admin tagged on a submission. Not a claim: anyone can still
# decide it, and anyone can change the set. See Project#retag!.
class ProjectAssignment < ApplicationRecord
  belongs_to :project
  belongs_to :reviewer, class_name: "User"

  validates :reviewer_id, uniqueness: { scope: :project_id }
end
