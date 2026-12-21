# frozen_string_literal: true

module Airtable
  # Written once per round, never updated: a reship is a new row pointing back at the last one.
  class YswsRow
    include Hours

    # Every figure in the text cells keeps two decimals ("3.40h", not "3.4h"); HOURS_FIELD stays a number.
    def hours(seconds) = format("%.2f", super)

    HOURS_FIELD = "Optional - Override Hours Spent"
    # Left blank on purpose: when it is empty the base's own formula assembles the unified
    # justification from the per-topic fields below.
    OVERRIDE_JUSTIFICATION_FIELD = "Optional - Override Hours Spent Justification"

    HACKATIME_ID_FIELD = "Justification - Submitter Hackatime ID"
    HACKATIME_PROJECTS_FIELD = "Justification - Hackatime Project Name(s) + Date Range(s)"
    LAPSE_LINKS_FIELD = "Justification - Lapse Links, comma-separated"
    TECHNICAL_FIELD = "Justification - Specific Technical Features"
    DEFLATION_FIELD = "Justification - Deflation Justification"
    ADDITIONAL_FIELD = "Justification - Additional Justification"
    ALTERNATE_TRACKING_FIELD = "Justification - Alternate Tracking Method"
    DUPLICATE_FIELD = "Optional - Override Duplicate Justification"
    GITHUB_FIELD = "GitHub Username"
    HOUR_JUSTIFICATION_LABEL = "Hour justification:"

    SUBMISSION_FIELDS = {
      "Code URL" => :repo_url,
      "Playable URL" => :demo_url,
      "Description" => :description
    }.freeze

    PARTICIPANT_FIELDS = {
      "First Name" => :submission_first_name,
      "Last Name" => :submission_last_name,
      "Email" => :email,
      "Address (Line 1)" => :address_line_1,
      "Address (Line 2)" => :address_line_2,
      "City" => :city,
      "State / Province" => :state,
      "ZIP / Postal Code" => :postal_code,
      "Country" => :country
    }.freeze

    def self.for(review) = new(review).fields

    # Replaces the line, which can run over several rows of the cell, and leaves every other part of the cell as it stands.
    def self.with_hour_justification(cell, text)
      line = "#{HOUR_JUSTIFICATION_LABEL} #{text}"
      if cell.include?(HOUR_JUSTIFICATION_LABEL)
        return cell.sub(/^#{Regexp.escape(HOUR_JUSTIFICATION_LABEL)}.*?(?=\n+\[[A-Z ]+\]\n|\z)/m) { line }
      end

      inserted = cell.sub(/^Reviewer: .*$/) { |reviewer_line| "#{reviewer_line}\n#{line}" }
      inserted == cell ? [ cell.presence, line ].compact.join("\n\n") : inserted
    end

    def initialize(review)
      @review = review
      @project = review.project
      @user = review.project.user
    end

    def fields
      { HOURS_FIELD => review.approved_hours }
        .merge(justification_fields).merge(submission_fields).merge(participant_fields)
        .merge(screenshot_field).compact
    end

    def justification_fields
      {
        HACKATIME_ID_FIELD => user.hackatime_user_id.presence,
        HACKATIME_PROJECTS_FIELD => hackatime_projects_with_dates,
        LAPSE_LINKS_FIELD => lapse_links,
        TECHNICAL_FIELD => technical_features,
        DEFLATION_FIELD => deflation,
        ADDITIONAL_FIELD => additional,
        ALTERNATE_TRACKING_FIELD => review.alternate_tracking.presence,
        DUPLICATE_FIELD => duplicate_justification
      }
    end

    # Blank cells are dropped, not written: avoids overwriting a hand-filled cell with "" when a value is missing.
    # Read from what was shipped, since the member can edit the project between approval and payout.
    def submission_fields
      SUBMISSION_FIELDS.transform_values { |attribute| shipped.public_send(attribute).presence }
        .merge(GITHUB_FIELD => github_username)
    end

    def github_username
      shipped.repo_url.to_s[%r{\Ahttps?://(?:www\.)?github\.com/([A-Za-z0-9-]+)(?:/|\z)}i, 1]
    end

    def participant_fields
      PARTICIPANT_FIELDS.transform_values { |attribute| user.public_send(attribute).presence }
        .merge("Birthday" => user.birthday&.iso8601)
    end

    def screenshot_field
      screenshot = shipped.screenshot.attached? ? shipped.screenshot : project.screenshot
      return {} unless screenshot.attached? && Rails.application.config.app_url.present?

      { "Screenshot" => [ { url: url(routes.rails_blob_path(screenshot, only_path: true)) } ] }
    end

    def technical_features
      review.technical_features.to_s.strip.presence || "Nothing written by the reviewer."
    end

    def hour_justification_line
      text = hour_justification
      "#{HOUR_JUSTIFICATION_LABEL} #{text}" if text
    end

    # A correction saved from a returned review names its round. The original justified event carries
    # no round id: it is the reviewer's first one after this round's approval and before the next
    # decision, and nothing is read when the approval can't be tied to this round.
    def hour_justification
      corrected = project.events.where(kind: :justified).reorder(id: :desc).find do |event|
        event.details&.values_at("hour_review_id", "field") == [ review.id, "approval_justification" ]
      end
      return corrected.details["text"].presence if corrected
      return nil unless approval&.details&.dig("hour_review_id") == review.id

      later = project.events.where("id > ?", approval.id)
      next_decision_id = later.where(kind: %i[approved rejected]).minimum(:id)
      justified = later.where(kind: :justified, actor_id: approval.actor_id)
                       .where.not("body LIKE ?", "#{ReviewReturn::CORRECTION_PREFIX}%")
      justified = justified.where(id: ...next_decision_id) if next_decision_id
      justified.reorder(:id).pick(:body).to_s.strip.presence
    end

    def reviewer_adjusted? = reviewer_seconds != review.computed_seconds

    def hackatime_linked? = linked_names.any?

    def deflation
      [ "Tracked: #{hours(review.tracked_seconds)}h this ship",
        deflation_line, art_line, *art_sources_line, adjustment_line, *correction_lines,
        "Approved: #{hours(review.approved_seconds)}h" ].join("\n")
    end

    private

    attr_reader :review, :project, :user

    def shipped = review.ship_snapshot || project

    # The format the base asks for: "name M/D/YYYY-M/D/YYYY, name2 M/D/YYYY-M/D/YYYY".
    def hackatime_projects_with_dates
      names = linked_names
      return nil if names.empty?

      range = "#{short(window_start)}-#{short(window_end)}"
      names.map { |name| "#{name} #{range}" }.join(", ")
    end

    def art_line
      share = "#{(HourReview::ART_SHARE * 100).to_i}%"
      return "Art cap (#{share}): no art time tracked this ship" if review.window_art_seconds.zero?
      return "Art cap (#{share}): #{hours(review.window_art_seconds)}h of art time, all counted" if review.art_deduction_seconds.zero?

      "Art cap (#{share}): #{hours(review.window_art_seconds)}h of art time reduced to #{hours(review.kept_art_seconds)}h " \
      "so art is #{share} of the #{hours(review.computed_seconds)}h total"
    end

    def art_sources_line
      snapshot = review.ship_snapshot
      return nil if snapshot.nil? || review.window_art_seconds.zero?

      sources = [ *art_tool_sources(snapshot), *art_lapse_sources(snapshot), art_overlap_source(snapshot) ].compact
      "Art sources: #{sources.join(', ')}" if sources.any?
    end

    def art_tool_sources(snapshot)
      by_language = snapshot.art_seconds_by_language || { "Aseprite/Blender" => snapshot.art_seconds.to_i }
      by_language.select { |_, seconds| seconds.positive? }.sort_by { |_, seconds| -seconds }
                 .map { |language, seconds| "#{language} (Hackatime extension) #{hours(seconds)}h" }
    end

    def art_lapse_sources(snapshot)
      snapshot.art_lapse_seconds_by_id.map do |id, seconds|
        "Lapse #{Lapse::Client::Timelapse.url_for(id)} tagged art (#{hours(seconds)}h)"
      end
    end

    def art_overlap_source(snapshot)
      overlap = snapshot.art_seconds.to_i + snapshot.lapse_art_seconds - snapshot.window_art_seconds
      "minus #{hours(overlap)}h recorded by both a Hackatime extension and a timelapse" if overlap.positive?
    end

    # Timelapses made inside this round's window. A Lapse outage must not stop the export, so a
    # failed lookup leaves the cell empty.
    def lapse_links
      tags = LapseClassification.where(project: project).pluck(:lapse_id, :kind).to_h
      Lapse::ProjectTimelapses.call(project).timelapses
           .select { |t| t.created_at.to_date.between?(window_start, window_end) }
           .sort_by(&:created_at)
           .map { |t| "#{t.url} (#{tags[t.id] ? "tagged #{tags[t.id]}" : 'untagged'})" }.join(", ").presence
    end

    # A reship names every ship before it, with the round's admin page and the unified record the
    # earlier row was submitted as, so the duplicate check can be answered without a hunt.
    def duplicate_justification
      return nil unless reship?

      lines = ship_events[0...-1].each_with_index.map do |event, index|
        "Ship #{index + 1}: #{earlier_ship_reference(event, ship_events[index + 1])}"
      end
      [ "This is a reship (overall ship ##{ship_events.size} of this project). Previous ships:",
        *lines ].join("\n")
    end

    def earlier_ship_reference(ship_event, next_ship_event)
      earlier = project.hour_reviews.where(created_at: ship_event.created_at...next_ship_event.created_at)
                       .where.not(airtable_record_id: nil).order(:created_at).last
      return "not approved, nothing exported" if earlier.nil?

      "#{url(routes.review_unified_review_path(earlier))} #{unified_record_id_for(earlier)}"
    end

    def unified_record_id_for(earlier)
      YswsRecord.fetch(earlier).unified_record_value || "#{earlier.airtable_record_id} (not yet submitted to Unified)"
    rescue Client::Error => e
      Rails.logger.warn("[airtable] could not read record #{earlier.airtable_record_id}: #{e.message}")
      "#{earlier.airtable_record_id} (unified record id unavailable)"
    end

    def additional
      [ submission, ship_review, integrity_check, references ].join("\n\n")
    end

    # The exact window the hours were fetched for. Rounds from before snapshots fall back to their
    # own ship events, never the project's current state, so a row for an earlier round stays true.
    def window_start
      return review.ship_snapshot.window_start_at.to_date if review.ship_snapshot

      (previous_ship&.created_at || user.counting_start_on || project.created_at).to_date
    end

    def window_end
      return review.ship_snapshot.window_end_at.to_date if review.ship_snapshot

      (this_ship&.created_at || review.created_at).to_date
    end

    def linked_names
      review.ship_snapshot ? review.ship_snapshot.link_names : project.hackatime_links.map(&:hackatime_project_name)
    end

    def ship_events
      @ship_events ||= project.events.where(kind: %i[shipped reshipped])
                              .where(created_at: ..(approval&.created_at || review.created_at))
                              .reorder(:created_at, :id).to_a
    end

    # A ship that follows only rejected ships is the project's first row in the base. A reverted
    # round still counts while its row or its unified record exists.
    def reship?
      earlier = project.hour_reviews.where("id < ?", review.id)
      earlier.live.or(earlier.exported).or(earlier.where.not(unified_submitted_at: nil)).exists?
    end

    def this_ship = ship_events.last

    def previous_ship = ship_events[-2]

    def short(date) = date ? date.strftime("%-m/%-d/%Y") : "unknown"

    def submission
      block("SUBMISSION", [
        "Submitted: #{stamp(this_ship&.created_at || project.shipped_at)}",
        "Reship: #{reship? ? "yes (ship ##{ship_events.size})" : "no"}",
        previous_line,
        "Submitter: #{named(user.display_name, user.slack_id)}",
        last_name_line,
        "Hackatime projects: #{hackatime_names}",
        devlog_line
      ])
    end

    # Rounds from before snapshots have no window to count devlogs in.
    def devlog_line
      snapshot = review.ship_snapshot
      return nil if snapshot.nil?

      devlogs = snapshot.devlogs
      "Devlogs: #{devlogs.count} covering #{hours(devlogs.sum(:covered_seconds))}h at " \
        "#{url(routes.project_path(project, ship: snapshot.number))}"
    end

    def ship_review
      block("SHIP REVIEW", [
        "Decided: #{stamp(approval&.created_at)}",
        "Reviewer: #{named(reviewer_name, review.reviewer&.slack_id)}",
        hour_justification_line
      ])
    end

    def integrity_check
      block("INTEGRITY CHECK", [
        "Outcome: #{integrity_line}",
        "Completed: #{stamp(project.integrity_checked_at)}",
        "Check ID: #{project.fraud_project_id.presence || "none"}",
        "Checked by: Telescreen"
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
               "#{hours(review.window_ai_seconds)}h of AI coding counted in full"
      end

      "AI deflation: #{hours(review.window_ai_seconds)}h tracked as AI coding reduced to " \
      "#{hours(review.window_ai_seconds - review.ai_deduction_seconds)}h, leaving " \
      "#{hours(review.tracked_seconds - review.ai_deduction_seconds)}h of the #{hours(review.tracked_seconds)}h tracked"
    end

    def adjustment_line
      unless reviewer_adjusted?
        return "Reviewer adjustment: none, approved for the full " \
               "#{hours(review.computed_seconds)}h reviewed"
      end

      "Reviewer adjustment: #{hours(reviewer_seconds)}h of #{hours(review.computed_seconds)}h reviewed " \
      "approved (#{"+" if reviewer_seconds > review.computed_seconds}#{hours(reviewer_seconds - review.computed_seconds)}h)" \
      "#{": #{review.justification.strip}" if review.justification.present?}"
    end

    # What the reviewer approved, before any correction changed the round's hours.
    def reviewer_seconds
      corrections.first&.details&.dig("approved_seconds", "from") || review.approved_seconds
    end

    def corrections
      @corrections ||= AdminAction.where(target: project, action: "hour_review.correct").order(:id)
                                  .select { |action| action.details&.dig("hour_review_id") == review.id }
    end

    def correction_lines
      proposed = proposed_deduction
      # An earlier outcome's deduction must not be quoted next to the hours a later outcome proposed.
      checked_at = project.integrity_checked_at
      answer = corrections.reverse.find { deduction?(it) && (checked_at.nil? || it.created_at >= checked_at) } if proposed
      lines = corrections.map do |action|
        from, to = action.details["approved_seconds"].values_at("from", "to")
        change = "approved hours changed from #{hours(from)}h to #{hours(to)}h"
        next "Correction: #{change}: #{action.details["reason"]}" unless deduction?(action)

        "Fraud review:#{"#{proposed}, " if action == answer}#{change}"
      end
      if proposed && answer.nil? && project.integrity_passed?
        lines << "Fraud review:#{proposed}, approved hours not changed"
      end
      lines
    end

    def deduction?(action) = action.details["reason"] == Project::DEDUCTION_REASON

    # A reship clears the proposed hours, and they only ever describe the latest round.
    def proposed_deduction
      seconds = project.integrity_deflate_seconds.to_i
      "Telescreen proposed removing #{hours(seconds)}h" if seconds.positive? && review.current_round?
    end

    def approval
      @approval ||= project.events.where(kind: :approved).order(:created_at)
                           .find { |event| event.details&.dig("hour_review_id") == review.id } ||
                    project.events.where(kind: :approved).order(:created_at).last
    end

    def previous_line
      earlier = project.hour_reviews.where.not(id: review.id)
                       .where.not(airtable_record_id: nil).newest_first.first
      return nil if earlier.nil?

      "Previous round: #{earlier.airtable_record_id} (#{hours(earlier.approved_seconds)}h approved)"
    end

    def last_name_line
      "They contacted staff because they do not have a last name in their documents." if user.last_name_override?
    end

    def hackatime_names = linked_names.any? ? linked_names.join(", ") : "none linked"

    def reviewer_name = review.reviewer&.display_name || "unattributed"

    def named(name, slack_id) = "#{name} (#{slack_id.presence || "no Slack ID"})"

    def block(heading, lines)
      [ "[#{heading}]", *lines.compact ].join("\n")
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
