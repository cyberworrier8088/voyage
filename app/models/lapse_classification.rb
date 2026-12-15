# frozen_string_literal: true

# What a Lapse timelapse recorded, per project. Only `art` counts toward HourReview::ART_SHARE. The member sets it
# when attaching the timelapse to a devlog, and a reviewer sets it for the rest; a reviewer's choice is final.
class LapseClassification < ApplicationRecord
  KINDS = { art: 0, hardware: 1, other: 2 }.freeze

  belongs_to :project
  belongs_to :classified_by, class_name: "User", optional: true

  enum :kind, KINDS, validate: true

  validates :lapse_id, presence: true, uniqueness: { scope: :project_id }
  validates :duration_seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :recorded_at, presence: true

  scope :recorded_within, ->(range) { where(recorded_at: range) }

  def self.kind_names = KINDS.keys.map(&:to_s)

  # A member's choice never replaces one a reviewer made.
  def self.record!(project:, timelapse:, kind:, by:)
    classification = find_or_initialize_by(project: project, lapse_id: timelapse.id)
    return classification if classification.persisted? && by == project.user && classification.set_by_staff?

    classification.update!(kind: kind, classified_by: by,
                           duration_seconds: timelapse.duration.to_i, recorded_at: timelapse.created_at)
    classification
  end

  # Lengths only change while Lapse processes a timelapse, so only a project with a zero-length tag is looked up.
  def self.refresh_unprocessed!(project)
    return unless where(project: project, duration_seconds: 0).exists?

    result = Lapse::ProjectTimelapses.call(project)
    refresh_durations!(project, result.timelapses) if result.ok?
  end

  # A timelapse tagged while Lapse was still processing it has no length yet.
  def self.refresh_durations!(project, timelapses)
    tags = where(project: project, lapse_id: timelapses.map(&:id)).index_by(&:lapse_id)
    timelapses.each do |timelapse|
      tag = tags[timelapse.id]
      next if tag.nil? || tag.duration_seconds == timelapse.duration.to_i

      tag.update!(duration_seconds: timelapse.duration.to_i, recorded_at: timelapse.created_at)
    end
  end

  def set_by_staff? = classified_by_id.present? && classified_by_id != project.user_id
end
