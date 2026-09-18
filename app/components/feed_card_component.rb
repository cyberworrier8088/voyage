# frozen_string_literal: true

class FeedCardComponent < Ui::BaseComponent
  def initialize(project:, devlog:, viewer:, activity:, following:, follower_count:)
    @project = project
    @devlog = devlog
    @viewer = viewer
    @activity = activity
    @following = following
    @follower_count = follower_count
  end

  private

  attr_reader :project, :devlog, :viewer, :activity, :following, :follower_count

  def project_page = project_path(project)

  def hours = project.counted_hours
end
