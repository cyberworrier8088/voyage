# frozen_string_literal: true

# Where a submission is, what happens to it next, and roughly when.
#
# The pain of waiting is not the delay, it is not knowing whether anything is
# happening. A page that says "submitted" and nothing else leaves somebody
# refreshing it to find out whether they have been forgotten, so this draws the
# three stages a submission passes through and marks the one it is in.
#
# Two rules hold the copy honest. It says what happens next and never what
# arrives at the end. It says "a reviewer reads it and writes back", never "you
# will be approved", because nobody has decided that and the person who does
# decide it has not seen the work yet. And the wait it quotes is measured, not
# promised: see Reviews::Pace, which declines to answer rather than guess.
class SubmissionStatusComponent < Ui::BaseComponent
  # Glyph, name and the sentence that stage is making. The last one is written
  # so that it is true of a rejection as well as an approval.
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

  # A draft has not entered the process, so there is no progress through it to
  # draw. Rendering an all-grey trail there would say "waiting" about something
  # nobody is waiting on.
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

  # The current stage is the loud one. Nothing behind it is greyed out to the
  # point of looking disabled: those steps happened, and a trail that dims its
  # own history reads as a list of things that went wrong.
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

  # Said in the participant's own timezone, because "shipped on the 3rd" has to
  # agree with the day they remember shipping it.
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

  # Deliberately phrased as history rather than as an estimate, and only shown
  # at all once Reviews::Pace has enough decided submissions behind it.
  def pace_line
    return nil unless pace.known?

    "Recently, submissions have been decided about #{helpers.distance_of_time_in_words(pace.typical_seconds)} " \
      "after shipping. That is what has happened so far, not a promise."
  end

  def wrapper_attrs = merge_attrs("space-y-4", @options)
end
