# frozen_string_literal: true

# What Hackatime says a submission cost, split by how it was written.
#
# The number a reviewer approves is not the number Hackatime reports, for two
# reasons that both live here:
#
#   * time Hackatime attributes to AI coding counts for a third of itself, and
#   * a round only ever covers the hours tracked since the previous round, so a
#     reship is never paid again for hours an earlier round already settled.
#
# Both are worked out before the reviewer sees the form, and the box below is
# pre-filled with the answer. Moving it is allowed and takes one line saying
# why, which is kept in the review history.
class HoursBreakdownComponent < Ui::BaseComponent
  # Kept beside the rule it explains, and shown to the reviewer verbatim.
  AI_NOTE = "Hackatime's AI-coding time counts for a third of itself. " \
            "The figure below already has that taken off."

  def initialize(project:, review: nil, **options)
    @project = project
    @review = review
    @options = options
  end

  private

  attr_reader :project

  # The round the reviewer is about to decide, pre-filled.
  def review = @review ||= project.next_hour_review

  def links = @links ||= project.hackatime_links.to_a

  # The filter only earns its place when there is something to filter.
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

  # Nothing to say about the split when Hackatime has never answered for any of
  # the linked projects. Saying "0h AI" there would be a claim nobody made.
  def split_known? = project.ai_split_known?

  def reshipped? = project.reviewed_seconds.positive?

  def hours(seconds) = (seconds / 3600.0).round(1)

  def percent(share) = (share * 100).round

  def wrapper_attrs = merge_attrs("space-y-4", @options)
end
