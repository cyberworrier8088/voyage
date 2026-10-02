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

  def hours = project.counted_hours
end
