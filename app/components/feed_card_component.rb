# frozen_string_literal: true

class FeedCardComponent < Ui::BaseComponent
  def initialize(devlog:, viewer:, activity:, following:, follower_count:)
    @devlog = devlog
    @viewer = viewer
    @activity = activity
    @following = following
    @follower_count = follower_count
  end

  private

  attr_reader :devlog, :viewer, :activity, :following, :follower_count

  def project = devlog.project

  def project_page = project_path(project)

  def hours
    return if devlog.covered_hours < 0.1

    helpers.number_with_precision(devlog.covered_hours, precision: 1, strip_insignificant_zeros: true)
  end

  def posted_ago = helpers.short_time_ago(devlog.created_at)
end
