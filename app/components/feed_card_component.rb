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

  def posted_ago
    seconds = (Time.current - devlog.created_at).to_i
    if seconds < 1.hour then "#{[ seconds / 60, 1 ].max}m ago"
    elsif seconds < 1.day then "#{seconds / 1.hour}h ago"
    else "#{seconds / 1.day}d ago"
    end
  end
end
