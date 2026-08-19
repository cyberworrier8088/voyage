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
    # The kinds the filter keeps: a ship is the work being handed in and a
    # devlog is the work being described, and between them they are the whole
    # story of what somebody did. Everything else is the panel's own paperwork.
    KEPT_KINDS = %w[shipped reshipped devlogged].freeze

    # `filterable:` adds the reviewer's "ships and devlogs only" tick. Off by
    # default: it is a tool for reading a long internal history, and there is
    # nothing on a participant's own timeline it would usefully hide.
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

    def folded? = @recent.present? && events.size > @recent

    def older_events = folded? ? events[0...-@recent] : []

    def recent_events = folded? ? events.last(@recent) : events
  end
end
