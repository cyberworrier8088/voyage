# frozen_string_literal: true

module Ui
  # A submission's paper trail, oldest first.
  #
  # One component for both audiences. The participant's page hands it only the
  # shared entries and the review panel hands it everything, so the decision
  # about who may read what is made once, in the controller, by choosing the
  # collection — never here by hiding a rendered row. A component that filters
  # for privacy is one careless `else` away from leaking.
  #
  #   render Ui::TimelineComponent.new(events: @project.shared_events)
  #   render Ui::TimelineComponent.new(events: @project.events)
  class TimelineComponent < BaseComponent
    # Glyph, tone and the verb the entry reads as. Dingbats rather than emoji,
    # to match the glyph keys and the buttons: this app's icon set is one the
    # 1990s would recognise.
    ENTRY = {
      "shipped" => { glyph: "⚑", tone: :brass, verb: "shipped this" },
      "reshipped" => { glyph: "⚑", tone: :brass, verb: "shipped this again" },
      "commented" => { glyph: "✎", tone: :arcane, verb: "commented" },
      "rejected" => { glyph: "✖", tone: :ember, verb: "sent this back" },
      "approved" => { glyph: "✔", tone: :verdant, verb: "approved this" },
      "justified" => { glyph: "⚖", tone: :arcane, verb: "recorded the case for the decision" },
      "edited" => { glyph: "±", tone: :neutral, verb: "changed" },
      "deleted" => { glyph: "⊘", tone: :ember, verb: "took this down" },
      "restored" => { glyph: "↺", tone: :verdant, verb: "put this back" }
    }.freeze

    FALLBACK = { glyph: "·", tone: :neutral, verb: "did something" }.freeze

    def initialize(events:, empty_message: "Nothing has happened yet.")
      @events = events
      @empty_message = empty_message
    end

    private

    attr_reader :empty_message

    # Materialised once: the template walks it twice (once for the entries, once
    # to know whether the last one is the last one) and it is nearly always a
    # relation that has not been loaded yet.
    def events = @loaded ||= @events.to_a

    def entry(event) = ENTRY.fetch(event.kind, FALLBACK)

    def glyph_classes(tone)
      base = "flex h-7 w-7 shrink-0 items-center justify-center chip text-sm"

      case tone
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
    def actor_name(event) = event.actor&.display_name || "A departed hand"

    # An edit's fields, in the order they appear on the form rather than
    # whatever order the diff came out of the database in.
    FIELD_ORDER = %w[title description repo_url demo_url screenshot].freeze

    def diff_rows(event)
      details = event.details.presence || {}
      details.sort_by { |field, _| FIELD_ORDER.index(field) || FIELD_ORDER.size }
    end

    def field_label(field) = field.humanize.sub(/\burl\b/i, "URL")

    def edited_summary(event)
      fields = diff_rows(event).map { |field, _| field_label(field).downcase }
      "changed #{fields.to_sentence}"
    end

    def headline(event)
      event.edited? ? edited_summary(event) : entry(event)[:verb]
    end
  end
end
