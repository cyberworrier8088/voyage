# frozen_string_literal: true

class HoursBreakdownComponent < Ui::BaseComponent
  include Hours

  def initialize(project:, review:)
    @project = project
    @review = review
  end

  private

  attr_reader :project, :review

  def snapshot = review.ship_snapshot

  def fetched? = snapshot&.fetched? || false

  def rows
    Array(snapshot&.links).map do |link|
      seconds = link["seconds"].to_i
      ai_seconds = [ link["ai_seconds"].to_i, seconds ].min
      { name: link["name"], seconds: seconds, ai_seconds: ai_seconds,
        hours: hours(seconds), ai_hours: hours(ai_seconds),
        share: seconds.zero? ? 0 : percent(ai_seconds.to_f / seconds) }
    end
  end

  def lapse_seconds = snapshot.window_lapse_seconds

  def without_lapse_seconds = snapshot.tracked_seconds - lapse_seconds

  def filterable? = rows.size > 1

  def total_share = percent(review.ai_share)

  def reshipped? = project.approved_seconds.positive?

  def window
    "#{helpers.short_date(snapshot.window_start_at)} to #{helpers.short_date(snapshot.window_end_at)}"
  end

  def percent(share) = (share * 100).round
end
