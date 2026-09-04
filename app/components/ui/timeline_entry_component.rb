# frozen_string_literal: true

module Ui
  # One row of Ui::TimelineComponent.
  #
  # Split out because the timeline renders entries in two places (recent, and
  # older ones under "Show previous") and both need to share markup.
  class TimelineEntryComponent < BaseComponent
    # Glyph, tone and verb per event kind. Dingbats, not emoji, to match the
    # rest of the icon set.
    ENTRY = {
      "shipped" => { glyph: "⚑", tone: :brass, verb: "shipped this" },
      "reshipped" => { glyph: "⚑", tone: :brass, verb: "shipped this again" },
      "commented" => { glyph: "✎", tone: :arcane, verb: "commented" },
      "devlogged" => { glyph: "✎", tone: :brass, verb: "wrote a devlog" },
      "rejected" => { glyph: "✖", tone: :ember, verb: "rejected this" },
      "approved" => { glyph: "✔", tone: :verdant, verb: "approved this" },
      "justified" => { glyph: "⚖", tone: :arcane, verb: "recorded the case for the decision" },
      "flagged" => { glyph: "⚠", tone: :ember, verb: "flagged this for an admin" },
      "unflagged" => { glyph: "↩", tone: :neutral, verb: "put this back in the queue" },
      "hours" => { glyph: "⧗", tone: :arcane, verb: "set the hours this was approved for" },
      "edited" => { glyph: "±", tone: :neutral, verb: "changed" },
      "deleted" => { glyph: "⊘", tone: :ember, verb: "took this down" },
      "restored" => { glyph: "↺", tone: :verdant, verb: "put this back" },
      "reverted" => { glyph: "⊘", tone: :ember, verb: "reverted the approval" },
      "returned" => { glyph: "↩", tone: :ember, verb: "returned this to the reviewer" }
    }.freeze

    FALLBACK = { glyph: "·", tone: :neutral, verb: "did something" }.freeze

    # Display order for an edit's fields, independent of the diff's DB order.
    FIELD_ORDER = %w[title description repo_url demo_url screenshot].freeze

    # `connected:` draws the line to the next entry; false on the last row.
    # `reviewable:` shows a devlog's answer inline, review panel only.
    # `devlogs:`/`hour_reviews:` are id-keyed preloads from the timeline, to
    # avoid a per-row fetch; nil means fetch it (a row rendered standalone).
    # `paid_ids:`/`latest_answered_id:` are the same preload pattern for the
    # payment pill and undo button.
    def initialize(event:, connected: true, reviewable: false, devlogs: nil,
                   hour_reviews: nil, paid_ids: nil, latest_answered_id: nil)
      @event = event
      @connected = connected
      @reviewable = reviewable
      @devlogs = devlogs
      @hour_reviews = hour_reviews
      @paid_ids = paid_ids
      @latest_answered_id = latest_answered_id
    end

    private

    attr_reader :event

    def connected? = @connected

    def entry = ENTRY.fetch(event.kind, FALLBACK)

    def glyph_classes
      base = "flex h-7 w-7 shrink-0 items-center justify-center chip text-sm"

      case entry[:tone]
      when :brass   then "#{base} bg-brass-700/25 text-brass-400 border-brass-600/50"
      when :verdant then "#{base} bg-verdant-700/30 text-verdant-300 border-verdant-500/45"
      when :ember   then "#{base} bg-ember-700/30 text-ember-300 border-ember-500/45"
      when :arcane  then "#{base} bg-arcane-700/30 text-arcane-300 border-arcane-500/45"
      else "#{base} bg-night-700/70 text-parchment-300 border-night-400/50"
      end
    end

    # Never blank: a deleted account's or system's entry still needs
    # attribution, or an audit line silently reads as the participant's doing.
    def actor_name = helpers.user_link(event.actor, class: "font-medium")

    # Falls back to the event's stored body if the devlog itself is gone.
    def devlog
      return nil unless event.devlogged?
      return @devlog if defined?(@devlog)

      id = event.details&.dig("devlog_id")
      @devlog = @devlogs ? @devlogs[id] : Devlog.find_by(id: id)
    end

    # Looked up by id stored on the entry, not by time, so two approvals of
    # the same reship on the same day each show the right hours.
    def hour_review
      return nil unless event.approved?
      return @hour_review if defined?(@hour_review)

      id = event.details&.dig("hour_review_id")
      @hour_review = @hour_reviews ? @hour_reviews[id] : HourReview.find_by(id: id)
    end

    # Only for the review panel, an unanswered devlog, and a reader who isn't
    # its author (unless they can review their own work).
    def answerable?
      return false unless @reviewable && devlog&.pending?

      reader = helpers.current_user
      return false if reader.blank? || !reader.can_review?

      devlog.user_id != reader.id || reader.can_review_own_work?
    end

    # Only in the review panel, and only on the last devlog answered on this
    # submission: see Devlog#undoable?.
    def undoable?
      return false unless @reviewable && devlog.present? && !devlog.pending?

      reader = helpers.current_user
      return false if reader.blank? || !reader.can_review?

      !devlog_paid? && devlog_latest_answer? && devlog.project.decidable?
    end

    def devlog_paid?
      @paid_ids ? @paid_ids.include?(devlog.id) : devlog.paid?
    end

    def devlog_latest_answer?
      @latest_answered_id ? @latest_answered_id == devlog.id : devlog.latest_answer?
    end

    def undo_button
      return nil unless undoable?

      render Ui::ButtonComponent.new(:ghost, size: :sm, method: :delete,
                                     href: helpers.undo_review_project_devlog_path(devlog.project, devlog),
                                     label: "↩ Undo")
    end

    # Review panel only; a participant's own history shows a text status
    # instead of this pill.
    def unanswered? = @reviewable && devlog&.pending?

    def diff_rows
      details = event.details.presence || {}
      details.sort_by { |field, _| FIELD_ORDER.index(field) || FIELD_ORDER.size }
    end

    def field_label(field) = field.humanize.sub(/\burl\b/i, "URL")

    def headline
      return entry[:verb] unless event.edited?

      "changed #{diff_rows.map { |field, _| field_label(field).downcase }.to_sentence}"
    end
  end
end
