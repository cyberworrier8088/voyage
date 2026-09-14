# frozen_string_literal: true

module Ui
  # Access control is the caller's job, not this component's: it never filters for privacy itself.
  class TimelineComponent < BaseComponent
    KEPT_KINDS = %w[shipped reshipped devlogged approved rejected reverted commented].freeze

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

    def devlogs
      @devlogs ||= begin
        ids = events.filter_map { |event| event.details&.dig("devlog_id") if event.devlogged? }
        Devlog.where(id: ids).includes(:project, :reviewer, media_attachment: :blob)
               .index_by(&:id)
      end
    end

    def hour_reviews
      @hour_reviews ||= begin
        ids = events.filter_map { |event| event.details&.dig("hour_review_id") if event.approved? }
        HourReview.where(id: ids).index_by(&:id)
      end
    end

    def paid_devlog_ids
      @paid_devlog_ids ||= Devlog.paid_ids(devlogs.keys)
    end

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
