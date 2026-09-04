# frozen_string_literal: true

module Airtable
  # One approval round as the YSWS submission base sees it. Written once per
  # round, never updated — a reship is a new row pointing back at the last one.
  class YswsRow
    # Field names as the programme's base names them, not ours.
    HOURS_FIELD = "Optional - Override Hours Spent"
    JUSTIFICATION_FIELD = "Optional - Override Hours Spent Justification"

    SUBMISSION_FIELDS = {
      "Code URL" => :repo_url,
      "Playable URL" => :demo_url,
      "Description" => :description
    }.freeze

    PARTICIPANT_FIELDS = {
      "First Name" => :postal_first_name,
      "Last Name" => :postal_last_name,
      "Email" => :email,
      "Address (Line 1)" => :address_line_1,
      "Address (Line 2)" => :address_line_2,
      "City" => :city,
      "State / Province" => :state,
      "Zip / Postal Code" => :postal_code,
      "Country" => :country
    }.freeze

    def self.for(review) = new(review).fields

    # `reviewer_reasoning:` replaces the stored justification when a returned
    # review is resolved with a corrected one — see Airtable::YswsRecord.
    def initialize(review, reviewer_reasoning: nil)
      @review = review
      @project = review.project
      @user = review.project.user
      @reviewer_reasoning = reviewer_reasoning
    end

    # Always written, even when nobody adjusted the hours, so the cell reads
    # as "nothing changed" rather than "forgot to finish".
    def fields
      {
        HOURS_FIELD => review.approved_hours,
        JUSTIFICATION_FIELD => justification
      }.merge(submission_fields).merge(participant_fields).merge(screenshot_field).compact
    end

    # Blank cells are dropped, not written: avoids overwriting a hand-filled
    # cell with "" when a value is simply missing.
    def submission_fields
      SUBMISSION_FIELDS.transform_values { |attribute| project.public_send(attribute).presence }
    end

    def participant_fields
      PARTICIPANT_FIELDS.transform_values { |attribute| user.public_send(attribute).presence }
        .merge("Birthday" => user.birthday&.iso8601)
    end

    # Airtable fetches attachments by URL, so the screenshot must be
    # reachable from outside.
    def screenshot_field
      return {} unless project.screenshot.attached? && Rails.application.config.app_url.present?

      { "Screenshot" => [ { url: url(routes.rails_blob_path(project.screenshot, only_path: true)) } ] }
    end

    def justification
      [ submission, hours, ship_review, integrity_check, references ].join("\n\n")
    end

    private

    attr_reader :review, :project, :user

    def submission
      block("SUBMISSION", [
        "Submitted: #{stamp(project.shipped_at)}",
        "Reship: #{project.shipped_before? ? "yes" : "no"}",
        previous_line,
        "Submitter: #{named(user.display_name, user.slack_id)}",
        "Hackatime projects: #{hackatime_names}"
      ])
    end

    def hours
      block("HOURS", [
        "Tracked: #{review.window_hours}h this ship, #{review.tracked_hours}h in total",
        deflation_line,
        adjustment_line,
        "Approved: #{review.approved_hours}h",
        *reviewer_text("REVIEWER REASONING", @reviewer_reasoning || review.justification)
      ])
    end

    # Named for the stage, not "review" — the row carries two reviews.
    def ship_review
      block("SHIP REVIEW", [
        "Decided: #{stamp(approval&.created_at)}",
        "Reviewer: #{named(reviewer_name, review.reviewer&.slack_id)}"
      ])
    end

    # Called "integrity check" here and anywhere a participant/organiser can
    # read it; "fraud review" is internal-only terminology.
    def integrity_check
      block("INTEGRITY CHECK", [
        "Outcome: #{integrity_line}",
        "Completed: #{stamp(project.integrity_checked_at)}",
        "Check ID: #{project.fraud_project_id.presence || "none"}",
        "Checked by: Joe",
        integrity_reason_line
      ])
    end

    def references
      block("LINKS", [
        "Project: #{url(routes.project_path(project))}",
        "Review (admin only): #{url(routes.review_project_path(project))}",
        "Second pass (admin only): #{url(routes.review_unified_review_path(review))}"
      ])
    end

    def deflation_line
      return "AI deflation: none, no AI coding tracked this ship" if review.window_ai_seconds.zero?

      unless review.ai_reduced
        return "AI deflation: none, the reviewer switched the reduction off and " \
               "#{review.window_ai_hours}h of AI coding counted in full"
      end

      kept = (review.window_ai_seconds - review.ai_deduction_seconds) / 3600.0

      "AI deflation: #{review.window_ai_hours}h tracked as AI coding reduced to " \
      "#{kept.round(1)}h, leaving #{review.computed_hours}h of the " \
      "#{review.window_hours}h tracked"
    end

    # Only the reviewer's own change on top of the AI reduction reported above.
    def adjustment_line
      unless review.adjusted?
        return "Reviewer adjustment: none, approved for the full " \
               "#{review.computed_hours}h reviewed"
      end

      "Reviewer adjustment: #{review.approved_hours}h of #{review.computed_hours}h reviewed " \
      "approved (#{format("%+.1f", review.manual_adjustment_seconds / 3600.0)}h)"
    end

    def integrity_reason_line
      return nil if project.integrity_reason.blank?

      "Note: #{project.integrity_reason}"
    end

    # The timestamp source; the reviewer's message to the participant stays
    # in Voyage, linked at the bottom instead.
    def approval
      @approval ||= project.events.where(kind: :approved).order(:created_at).last
    end

    def previous_line
      earlier = project.hour_reviews.where.not(id: review.id)
                       .where.not(airtable_record_id: nil).newest_first.first
      return nil if earlier.nil?

      "Previous round: #{earlier.airtable_record_id} (#{earlier.approved_hours}h approved)"
    end

    def hackatime_names
      names = project.hackatime_links.map(&:hackatime_project_name)
      names.any? ? names.join(", ") : "none linked"
    end

    def reviewer_name = review.reviewer&.display_name || "unattributed"

    def named(name, slack_id) = "#{name} (#{slack_id.presence || "no Slack ID"})"

    def block(heading, lines)
      [ "[#{heading}]", *lines.compact ].join("\n")
    end

    # Opened/closed markers so free-text content can't be mistaken for a
    # generated line.
    def reviewer_text(heading, text)
      return [ "[#{heading}] nothing written" ] if text.blank?

      [ "", "[#{heading}]", text.to_s.strip, "[END #{heading}]" ]
    end

    def integrity_line
      return "not run" if project.integrity_unchecked?

      [ project.integrity_status,
        ("trust score #{project.integrity_trust_score}" if project.integrity_trust_score) ]
        .compact.join(", ")
    end

    def stamp(time) = time ? time.utc.iso8601 : "unknown"

    def url(path) = "#{Rails.application.config.app_url}#{path}"

    def routes = Rails.application.routes.url_helpers
  end
end
