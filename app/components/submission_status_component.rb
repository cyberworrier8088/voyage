# frozen_string_literal: true

# Where a submission is, what happens next, and roughly when.
#
# Two rules hold the copy honest. It says what happens next and never what
# arrives at the end: "a reviewer reads it and writes back", never "you will be
# approved". And the wait it quotes is measured rather than promised, by
# Reviews::Pace, which declines to answer rather than guess.
class SubmissionStatusComponent < Ui::BaseComponent
  # Each sentence is written so it is true of a rejection as well as an
  # approval.
  STAGES = [
    { key: :shipped, glyph: "⚑", name: "Shipped",
      detail: "Handed in and out of your hands." },
    { key: :queued, glyph: "☰", name: "With a reviewer",
      detail: "In the queue, oldest first." },
    { key: :decided, glyph: "⚖", name: "Decided",
      detail: "A reviewer reads it and writes back either way." }
  ].freeze

  def initialize(project:, pace: nil, **options)
    @project = project
    @pace = pace
    @options = options
  end

  # A draft has not entered the process: an all-grey trail would say "waiting"
  # about something nobody is waiting on.
  def render? = !@project.draft?

  private

  attr_reader :project

  def pace = @pace ||= Reviews::Pace.call(project)

  # 0 shipped, 1 with a reviewer, 2 decided.
  def reached
    return 2 if project.approved? || project.rejected?

    1
  end

  def state_for(index)
    return :done if index < reached
    return :current if index == reached

    :ahead
  end

  # Nothing behind the current stage is dimmed to the point of looking
  # disabled: those steps happened.
  def marker_classes(state)
    base = "flex h-8 w-8 shrink-0 items-center justify-center chip text-sm"

    case state
    when :done    then "#{base} bg-brass-700/25 text-brass-400 border-brass-600/50"
    when :current then "#{base} bg-verdant-700/30 text-verdant-300 border-verdant-500/45"
    else "#{base} bg-night-800/70 text-parchment-500 border-night-400/40"
    end
  end

  def name_classes(state)
    state == :ahead ? "text-sm text-parchment-500" : "text-sm text-parchment-100"
  end

  # In their own timezone, so it agrees with the day they remember shipping it.
  def shipped_on = project.shipped_at&.in_time_zone(project.user.time_zone_or_default)

  def queue_line
    return nil unless project.submitted? && pace.ahead.present?

    if pace.ahead.zero?
      "Yours is at the front of the queue."
    else
      "#{helpers.pluralize(pace.ahead, 'submission')} shipped before yours " \
        "#{pace.ahead == 1 ? 'is' : 'are'} still waiting."
    end
  end

  # History rather than an estimate, and only once Reviews::Pace has enough
  # decided submissions behind it.
  def pace_line
    return nil unless pace.known?

    "Recent submissions were decided #{helpers.distance_of_time_in_words(pace.typical_seconds)} " \
      "after shipping. That is what has happened, not a promise."
  end

  def wrapper_attrs = merge_attrs("space-y-4", @options)
end
