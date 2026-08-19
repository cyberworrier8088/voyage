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
    HOURS_FIELD = "Optional - Override Hours Spent"
    JUSTIFICATION_FIELD = "Optional - Override Hours Spent Justification"

    # The rest of the row the programme posts a prize from: what was built,
    # and who to send it to. Named exactly as the base names them, because a
    # field this app spells differently is a field Airtable drops.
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

    def initialize(review)
      @review = review
      @project = review.project
      @user = review.project.user
    end

    # Two fields, both written on every row. Airtable calls them optional; this
    # programme does not, so a round where nobody moved the number says so in
    # as many words rather than leaving the cell empty and looking like a row
    # somebody forgot to finish.
    def fields
      {
        HOURS_FIELD => review.approved_hours,
        JUSTIFICATION_FIELD => justification
      }.merge(submission_fields).merge(participant_fields).merge(screenshot_field).compact
    end

    # Blank cells are dropped rather than written: an address the identity
    # vault never sent is missing, and writing "" over a cell somebody filled
    # in by hand would lose it.
    def submission_fields
      SUBMISSION_FIELDS.transform_values { |attribute| project.public_send(attribute).presence }
    end

    def participant_fields
      PARTICIPANT_FIELDS.transform_values { |attribute| user.public_send(attribute).presence }
        .merge("Birthday" => user.birthday&.iso8601)
    end

    # Airtable takes an attachment as a list of URLs it fetches for itself, so
    # the screenshot has to be reachable from outside. Nothing is sent when
    # there is no screenshot or no host to address it by.
    def screenshot_field
      return {} unless project.screenshot.attached? && Rails.application.config.app_url.present?

      { "Screenshot" => [ { url: url(routes.rails_blob_path(project.screenshot, only_path: true)) } ] }
    end

    # The whole decision, in the order it was made: what was handed in, what
    # the hours came to and why, then what the reviewer said about it, then
    # where to go to check any of it.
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
        "Tracked: #{review.window_hours}h this round, #{review.tracked_hours}h in total",
        deflation_line,
        adjustment_line,
        # Last, so the block reads as the arithmetic that arrived at it rather
        # than as an answer with its working underneath.
        "Approved: #{review.approved_hours}h",
        *reviewer_text("REVIEWER REASONING", review.justification)
      ])
    end

    # The half a person did. Named for the stage rather than called "review",
    # because the row carries two of them and a reader has to be able to tell
    # which one a line belongs to.
    def ship_review
      block("SHIP REVIEW", [
        "Decided: #{stamp(approval&.created_at)}",
        "Reviewer: #{named(reviewer_name, review.reviewer&.slack_id)}"
      ])
    end

    # The half Joe did. Called the integrity check here and everywhere else a
    # participant or a programme organiser can read: "fraud review" is what it
    # is called inside this codebase and nowhere outside it.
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
        "Review (admin only): #{url(routes.review_project_path(project))}"
      ])
    end

    # Both halves of the AI rule, in the order they happened: what Hackatime
    # said was AI-written, what it was counted as, and what that left. "3.0h
    # came off" on its own never said what it came off, or from what.
    def deflation_line
      return "AI deflation: none, no AI coding tracked this round" if review.window_ai_seconds.zero?

      unless review.ai_reduced
        return "AI deflation: none, the reviewer switched the reduction off and " \
               "#{review.window_ai_hours}h of AI coding counted in full"
      end

      kept = (review.window_ai_seconds - review.ai_deduction_seconds) / 3600.0

      "AI deflation: #{review.window_ai_hours}h tracked as AI coding reduced to " \
      "#{kept.round(1)}h, leaving #{review.computed_hours}h of the " \
      "#{review.window_hours}h tracked"
    end

    # Only ever about what the reviewer did on top of the rule. The AI
    # reduction is the platform's doing and is reported above, so a round where
    # the reviewer took the computed figure says so rather than reading as an
    # adjustment nobody made.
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

    # The approval itself, which is where the timestamp of the decision comes
    # from. What the reviewer said to the participant stays in Voyage: it is
    # written to them, and the link at the bottom is how it is read.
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

    # The Slack id in brackets after the name: it is how anybody chases either
    # of them, and it is not worth a line of its own.
    def named(name, slack_id) = "#{name} (#{slack_id.presence || "no Slack ID"})"

    # Bracketed, so a heading cannot be mistaken for something somebody typed.
    def block(heading, lines)
      [ "[#{heading}]", *lines.compact ].join("\n")
    end

    # Opened and closed, so several paragraphs read as one answer and the
    # generated lines after them are plainly not part of it. The heading names
    # what is inside, so nothing has to explain the convention up front.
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
