# frozen_string_literal: true

module Ui
  # A submission's history, oldest first.
  #
  # Access control is the caller's job, not this component's: pass
  # `@project.shared_events` for participants or `@project.events` for
  # reviewers. This never filters for privacy itself.
  #
  #   render Ui::TimelineComponent.new(events: @project.shared_events)
  #   render Ui::TimelineComponent.new(events: @project.events, recent: 5)
  #
  # `recent:` keeps the newest few visible and folds the rest behind a
  # <details> "Show previous" toggle (still in the DOM for Ctrl+F).
  class TimelineComponent < BaseComponent
    KEPT_KINDS = %w[shipped reshipped devlogged approved rejected reverted commented].freeze

    # `filterable:` adds the reviewer-only "Hide non-ship events" tick.
    # `reviewable:` puts a devlog's answer on its own row instead of a separate panel.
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

    def events = @loaded ||= @events.to_a

    # Devlog ids live inside the event's JSON, so `includes` can't reach them.
    # Batches the lookup here instead of one query per row.
    def devlogs
      @devlogs ||= begin
        ids = events.filter_map { |event| event.details&.dig("devlog_id") if event.devlogged? }
        Devlog.where(id: ids).includes(:project, :reviewer, media_attachment: :blob)
               .index_by(&:id)
      end
    end

    # Same batching for the approved hour_review id.
    def hour_reviews
      @hour_reviews ||= begin
        ids = events.filter_map { |event| event.details&.dig("hour_review_id") if event.approved? }
        HourReview.where(id: ids).index_by(&:id)
      end
    end

    def paid_devlog_ids
      @paid_devlog_ids ||= Devlog.paid_ids(devlogs.keys)
    end

    # Computed once for the whole timeline instead of once per row.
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
