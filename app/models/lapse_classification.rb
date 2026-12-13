# frozen_string_literal: true

# What a Lapse timelapse recorded. Only `art` counts toward HourReview::ART_SHARE. The member sets it when
# attaching the timelapse to a devlog, and a reviewer sets it for the rest; a reviewer's choice is final.
class LapseClassification < ApplicationRecord
  KINDS = { art: 0, hardware: 1, other: 2 }.freeze

  belongs_to :project
  belongs_to :classified_by, class_name: "User", optional: true

  enum :kind, KINDS, validate: true

  validates :lapse_id, presence: true, uniqueness: true
  validates :duration_seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :recorded_at, presence: true

  scope :recorded_within, ->(range) { where(recorded_at: range) }

  def self.kind_names = KINDS.keys.map(&:to_s)

  def self.art_seconds(project, range) = where(project: project, kind: :art).recorded_within(range).sum(:duration_seconds)

  # A member's choice never replaces one a reviewer made.
  def self.record!(project:, timelapse:, kind:, by:)
    classification = find_or_initialize_by(lapse_id: timelapse.id)
    return classification if classification.persisted? && by == project.user && classification.set_by_staff?

    classification.update!(project: project, kind: kind, classified_by: by,
                           duration_seconds: timelapse.duration.to_i, recorded_at: timelapse.created_at)
    classification
  end

  def set_by_staff? = classified_by_id.present? && classified_by_id != project.user_id
end
