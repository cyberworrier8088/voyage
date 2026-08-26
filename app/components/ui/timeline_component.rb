# frozen_string_literal: true

module Ui
  # A submission's history, oldest first.
  #
  # One component for both audiences. The participant's page hands it only the
  # shared entries and the review panel hands it everything, so the decision
  # about who may read what is made once, in the controller, by choosing the
  # collection, never here by hiding a rendered row. A component that filters
  # for privacy is one careless `else` away from leaking.
  #
  #   render Ui::TimelineComponent.new(events: @project.shared_events)
  #   render Ui::TimelineComponent.new(events: @project.events, recent: 5)
  #
  # `recent:` keeps the newest few on screen and folds the rest behind a "Show
  # previous" toggle. The fold is a <details>, so everything is still in the
  # page for Ctrl+F and for a reader who opens it; it is only the default
  # height of the panel that changes.
  class TimelineComponent < BaseComponent
    # The kinds the filter keeps: the ships, the devlogs, the verdict on the
    # submission and what a reviewer said about it. What it hides is the
    # paperwork around those, the edits, the flags and the internal reasoning.
    KEPT_KINDS = %w[shipped reshipped devlogged approved rejected commented].freeze

    # `filterable:` adds the reviewer's "Hide non-ship events" tick. On by
    # default, because a long internal history is mostly paperwork and a
    # reviewer opens the page to read the work. Not offered on a participant's
    # own timeline, where there is nothing it would usefully hide.
    #
    # `reviewable:` puts the answer to a devlog on the devlog's own row. A
    # devlog panel of its own was the same writing twice on one screen, once to
    # read and once to answer, so the answer moved to where the reading is.
    def initialize(events:, empty_message: "Nothing has happened yet.", recent: nil,
                   filterable: false, reviewable: false)
      @events = events
      @empty_message = empty_message
      @recent = recent
      @filterable = filterable
      @reviewable = reviewable
    end

    private

    attr_reader :empty_message

    def filterable? = @filterable

    def reviewable? = @reviewable

    def wrapper_attrs
      return {} unless filterable?

      { data: { controller: "timeline-filter",
                timeline_filter_keep_value: KEPT_KINDS.to_json } }
    end

    # Materialised once: the template walks it more than twice and it is nearly
    # always a relation that has not been loaded yet.
    def events = @loaded ||= @events.to_a

    # Every devlog on the timeline in one query, handed to the rows.
    #
    # The id lives inside the entry's JSON, so `includes` on the events cannot
    # reach it and each row would otherwise fetch its own devlog, then its
    # reviewer, then its file. A ship with twenty devlogs in it was sixty
    # queries to draw one panel.
    def devlogs
      @devlogs ||= begin
        ids = events.filter_map { |event| event.details&.dig("devlog_id") if event.devlogged? }
        Devlog.where(id: ids).includes(:project, :reviewer, media_attachment: :blob)
               .index_by(&:id)
      end
    end

    # The same trick for the round an approval approved for: the id is inside
    # the entry's JSON, so each approved row would otherwise fetch its own.
    def hour_reviews
      @hour_reviews ||= begin
        ids = events.filter_map { |event| event.details&.dig("hour_review_id") if event.approved? }
        HourReview.where(id: ids).index_by(&:id)
      end
    end

    # Which of those devlogs have been paid, in one query rather than one per
    # row: the verdict pill asks this of every answered devlog on the panel.
    def paid_devlog_ids
      @paid_devlog_ids ||= Devlog.paid_ids(devlogs.keys)
    end

    # The one devlog an undo button could still belong to. Decided once for the
    # whole timeline (every devlog here is on the same submission), where each
    # row would otherwise re-ask the project.
    def latest_answered_devlog_id
      return @latest_answered_devlog_id if defined?(@latest_answered_devlog_id)

      project = devlogs.values.first&.project
      @latest_answered_devlog_id = project && Devlog.latest_answered_id_for(project)
    end

    def folded? = @recent.present? && events.size > @recent

    def older_events = folded? ? events[0...-@recent] : []

    def recent_events = folded? ? events.last(@recent) : events
  end
end
