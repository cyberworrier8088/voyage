# frozen_string_literal: true

# One thing to do next, and never none.
#
# A page that says "with the reviewers" and stops is a dead end: there is
# nothing on it to press, so the visit ends there and the next one depends on
# somebody remembering to come back. Every state of a submission has an obvious
# next act — even the ones where the honest answer is "nothing to do on this
# one, so start the next one" — and this says exactly one of them.
#
# One and not a menu. The paradox of choice ends more sessions than difficulty
# does, and three equally-weighted suggestions is a decision to make rather
# than a thing to do.
class NextActComponent < Ui::BaseComponent
  def initialize(project:, locked: false, **options)
    @project = project
    @locked = locked
    @options = options
  end

  def render? = act.present?

  private

  attr_reader :project

  # A locked round is the one case with genuinely nothing to offer: starting
  # another submission is not available and shipping this one is not either.
  # Saying so is better than pointing at a button that will refuse.
  def act
    return nil if @locked

    case project.status
    when "rejected" then rework
    when "submitted", "approved" then another
    end
  end

  def rework
    {
      title: "What to do next",
      body: "Change what the reviewer asked for, then ship it again from the top of this page. " \
            "The trail comes with it, so nobody has to be told twice.",
      label: "Edit this submission",
      href: helpers.edit_project_path(project),
      variant: :primary
    }
  end

  def another
    {
      title: "What to do next",
      body: project.approved? ? "This one is finished. The next one is not." :
                                "Nothing more to do on this one while it is in the queue.",
      label: "Start another submission",
      href: helpers.new_project_path,
      variant: project.approved? ? :primary : :secondary
    }
  end
end
