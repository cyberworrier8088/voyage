# frozen_string_literal: true

module Airtable
  # One approval round as the YSWS submission base sees it.
  #
  # Written once, when a submission has passed both stages of review, and again
  # per round after that: a reship is a second row that carries its own hours
  # and points back at the row before it. Nothing here is ever updated, so the
  # base reads as a history rather than as a current state.
  class YswsRow
    # The programme's field names, not ours. Grouped here because they are the
    # one thing in this file that a change to their base breaks.
    HOURS_FIELD = "Override - Hours"
    JUSTIFICATION_FIELD = "Override - Hours Justification"
    REVIEW_FIELD = "Review"

    def self.for(review) = new(review).fields

    def initialize(review)
      @review = review
      @project = review.project
      @user = review.project.user
    end

    def fields
      {
        HOURS_FIELD => review.approved_hours,
        JUSTIFICATION_FIELD => review.justification.presence,
        REVIEW_FIELD => template
      }.compact
    end

    # Everything a later reader needs to reconstruct the decision without this
    # database in front of them: who decided, on what, how the hours got to the
    # number they are, and where to go to see the rest.
    def template
      lines.compact.join("\n")
    end

    private

    attr_reader :review, :project, :user

    def lines
      [
        "Submitted: #{stamp(project.shipped_at)}",
        "Reship: #{project.shipped_before? ? "yes" : "no"}",
        previous_line,
        "Reviewer: #{reviewer_name}",
        "Reviewer Slack ID: #{review.reviewer&.slack_id || "none"}",
        "Submitter: #{user.display_name}",
        "Submitter Slack ID: #{user.slack_id || "none"}",
        "Hackatime projects: #{hackatime_names}",
        "Hours tracked: #{review.window_hours}h this round, #{review.tracked_hours}h in total",
        "Hours approved: #{review.approved_hours}h",
        deflation_line,
        adjustment_line,
        "Integrity check: #{integrity_line}",
        "Integrity checked: #{stamp(project.integrity_checked_at)}",
        "Integrity reviewer: #{project.integrity_reason.presence || "Joe"}",
        "Project: #{url(routes.project_path(project))}",
        "Review (admin only): #{url(routes.review_project_path(project))}",
        "",
        review_words
      ]
    end

    # The reviewer's own words to the participant, which is the part of this a
    # human actually reads.
    def review_words
      approval = project.events.where(kind: :approved).order(:created_at).last
      approval&.body.presence
    end

    def previous_line
      earlier = project.hour_reviews.where.not(id: review.id)
                       .where.not(airtable_record_id: nil).newest_first.first
      return nil if earlier.nil?

      "Previous round: #{earlier.airtable_record_id} (#{earlier.approved_hours}h approved)"
    end

    def deflation_line
      return "AI deflation: none" if review.window_ai_seconds.zero?
      unless review.ai_reduced
        return "AI deflation: switched off by the reviewer, " \
               "#{review.window_ai_hours}h of AI coding counted in full"
      end

      "AI deflation: #{review.ai_deduction_hours}h off, " \
      "#{review.window_ai_hours}h of AI coding counted at a third"
    end

    def adjustment_line
      return nil unless review.adjusted?

      "Reviewer adjustment: #{format("%+.1f", review.manual_adjustment_seconds / 3600.0)}h " \
      "from the computed #{review.computed_hours}h — #{review.justification}"
    end

    def integrity_line
      return "not run" if project.integrity_unchecked?

      [ project.integrity_status,
        ("trust score #{project.integrity_trust_score}" if project.integrity_trust_score) ]
        .compact.join(", ")
    end

    def hackatime_names
      names = project.hackatime_links.map(&:hackatime_project_name)
      names.any? ? names.join(", ") : "none linked"
    end

    def reviewer_name = review.reviewer&.display_name || "unattributed"

    def stamp(time) = time ? time.utc.iso8601 : "unknown"

    def url(path) = "#{Rails.application.config.app_url}#{path}"

    def routes = Rails.application.routes.url_helpers
  end
end
