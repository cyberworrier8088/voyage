# frozen_string_literal: true

# Hours breakdown a reviewer sees when approving a ship. Pre-fills the
# approved value with Hackatime hours adjusted for two things: AI-attributed
# time counts at 1/3, and hours already paid on a prior ship are excluded.
# Reviewer can override, with a required reason kept in review history.
class HoursBreakdownComponent < Ui::BaseComponent
  include Hours

  def initialize(project:, review: nil)
    @project = project
    @review = review
  end

  private

  attr_reader :project

  def review = @review ||= project.next_hour_review

  def links = @links ||= project.hackatime_links.to_a

  def filterable? = links.size > 1

  def rows
    links.map do |link|
      { name: link.hackatime_project_name,
        seconds: link.counted_seconds,
        ai_seconds: link.ai_seconds.to_i,
        known: link.ai_split_known?,
        hours: link.counted_hours,
        ai_hours: link.ai_hours,
        share: percent(link.ai_share) }
    end
  end

  def total_hours = hours(project.tracked_seconds)
  def total_ai_hours = hours(project.ai_tracked_seconds)

  def total_share
    project.tracked_seconds.zero? ? 0 : percent(project.ai_tracked_seconds.to_f / project.tracked_seconds)
  end

  # False when Hackatime has never reported an AI split — "0h AI" would be a
  # claim nobody made.
  def split_known? = project.ai_split_known?

  def reshipped? = project.reviewed_seconds.positive?

  def percent(share) = (share * 100).round
end
