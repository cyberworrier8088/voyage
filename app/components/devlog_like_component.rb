# frozen_string_literal: true

class DevlogLikeComponent < Ui::BaseComponent
  def initialize(devlog:, viewer:, activity:)
    @devlog = devlog
    @viewer = viewer
    @activity = activity
  end

  private

  attr_reader :devlog, :viewer, :activity

  def liked? = activity.liked?(devlog)

  def like_count = activity.like_count(devlog)

  def can_like? = viewer.present? && viewer.id != devlog.user_id

  def owner? = viewer.present? && viewer.id == devlog.user_id

  def like_label = like_count.positive? ? helpers.pluralize(like_count, "like") : "Like"
end
