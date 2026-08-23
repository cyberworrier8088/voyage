# frozen_string_literal: true

module Ui
  # One row of Ui::TimelineComponent.
  #
  # Split out because the timeline draws its entries in two places: the recent
  # ones, and the older ones inside the "Show previous" fold. One component
  # rather than the same markup twice, so a change to an entry cannot land in
  # only half of them.
  class TimelineEntryComponent < BaseComponent
    # Glyph, tone and the verb the entry reads as. Dingbats rather than emoji,
    # to match the glyph keys and the buttons: this app's icon set is one the
    # 1990s would recognise.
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
      "restored" => { glyph: "↺", tone: :verdant, verb: "put this back" }
    }.freeze

    FALLBACK = { glyph: "·", tone: :neutral, verb: "did something" }.freeze

    # An edit's fields, in the order they appear on the form rather than
    # whatever order the diff came out of the database in.
    FIELD_ORDER = %w[title description repo_url demo_url screenshot].freeze

    # `connected:` draws the line down to the next entry. False on the last one,
    # which has nothing under it to reach.
    #
    # `reviewable:` puts the answer to a devlog on the devlog's own row, for the
    # review panel and nowhere else.
    #
    # `devlogs:` and `hour_reviews:` are the timeline's own id-keyed loads of
    # them, so a row does not fetch its own. Nil means fetch it, which is what a
    # row rendered outside a timeline does.
    #
    # `paid_ids:` and `latest_answered_id:` are the same idea for the payment
    # pill and the undo button: the timeline answers both for every row at once.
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

    # A deleted account still leaves its decisions behind, and an entry with no
    # actor at all is the system's. Neither is allowed to render as blank: an
    # unattributed line in an audit trail reads as the participant's doing.
    # Linked to their page wherever they have one, which user_link decides.
    def actor_name = helpers.user_link(event.actor, class: "font-medium")

    # A devlog's row renders the devlog itself: the writing as markdown, the
    # file, the link and whichever verdict it has now. The body on the row is
    # only the opening, and is what a devlog that has since gone falls back to.
    def devlog
      return nil unless event.devlogged?
      return @devlog if defined?(@devlog)

      id = event.details&.dig("devlog_id")
      @devlog = @devlogs ? @devlogs[id] : Devlog.find_by(id: id)
    end

    # What an approval was approved for. The round is on the entry rather than
    # looked up by time, so a reship approved twice in a day says the right
    # number on each of them.
    def hour_review
      return nil unless event.approved?
      return @hour_review if defined?(@hour_review)

      id = event.details&.dig("hour_review_id")
      @hour_review = @hour_reviews ? @hour_reviews[id] : HourReview.find_by(id: id)
    end

    # An answer belongs on the row when the row is a devlog nobody has answered,
    # this is the panel that answers them, and the person reading it is not the
    # person who wrote it.
    def answerable?
      return false unless @reviewable && devlog&.pending?

      reader = helpers.current_user
      return false if reader.blank? || !reader.can_review?

      devlog.user_id != reader.id || reader.can_review_own_work?
    end

    # The way back from a mistaken answer. Only in the review panel, and only on
    # the last devlog answered on this submission: see Devlog#undoable?.
    def undoable?
      return false unless @reviewable && devlog.present? && !devlog.pending?

      reader = helpers.current_user
      return false if reader.blank? || !reader.can_review?

      !devlog_paid? && devlog_latest_answer? && devlog.project.decidable?
    end

    # The timeline hands down a set; a lone row asks for itself.
    def devlog_paid?
      @paid_ids ? @paid_ids.include?(devlog.id) : devlog.paid?
    end

    def devlog_latest_answer?
      @latest_answered_id ? @latest_answered_id == devlog.id : devlog.latest_answer?
    end

    # Drawn beside the verdict it undoes, on the same line, rather than
    # under it: it is one word about that verdict.
    def undo_button
      return nil unless undoable?

      render Ui::ButtonComponent.new(:ghost, size: :sm, method: :delete,
                                     href: helpers.undo_review_project_devlog_path(devlog.project, devlog),
                                     label: "↩ Undo")
    end

    # The pill beside "wrote a devlog". Only in the review panel: a
    # participant's own history says "Waiting on a reviewer" underneath in
    # words, which is the sentence somebody waiting wants rather than a chip.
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
