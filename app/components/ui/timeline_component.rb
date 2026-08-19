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
    def initialize(events:, empty_message: "Nothing has happened yet.", recent: nil)
      @events = events
      @empty_message = empty_message
      @recent = recent
    end

    private

    attr_reader :empty_message

    # Materialised once: the template walks it more than twice and it is nearly
    # always a relation that has not been loaded yet.
    def events = @loaded ||= @events.to_a

    def folded? = @recent.present? && events.size > @recent

    def older_events = folded? ? events[0...-@recent] : []

    def recent_events = folded? ? events.last(@recent) : events
  end
end
