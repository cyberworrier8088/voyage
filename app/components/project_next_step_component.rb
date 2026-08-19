# frozen_string_literal: true

# One thing to do next, and never none.
#
# A page that says "with the reviewers" and stops is a dead end: there is
# nothing on it to press, so the visit ends there and the next one depends on
# somebody remembering to come back. Every state of a submission has an obvious
# next act, even the ones where the honest answer is "nothing to do on this
# one, so start the next one", and this says exactly one of them.
#
# One and not a menu. The paradox of choice ends more sessions than difficulty
# does, and three equally-weighted suggestions is a decision to make rather
# than a thing to do.
class ProjectNextStepComponent < Ui::BaseComponent
  # `bare:` drops the panel around it, for the one caller that already has a
  # card of its own: a verdict and its next act are one piece of news, and two
  # boxes stacked is what made the page read as two.
  def initialize(project:, locked: false, bare: false, **options)
    @project = project
    @locked = locked
    @bare = bare
    @options = options
  end

  def render? = act.present?

  private

  attr_reader :project, :bare

  # A locked round is the one case with genuinely nothing to offer: starting
  # another submission is not available and shipping this one is not either.
  # Saying so is better than pointing at a button that will refuse.
  def act
    return nil if @locked

    case project.status
    when "draft" then project.missing_to_ship.any? ? add_links : devlog
    when "rejected" then rework
    # Nothing to do while a reviewer has it is true of the submission and not of
    # the work, so an open devlog slot is offered ahead of starting another.
    when "submitted" then devlog || another
    when "approved" then another
    end
  end

  # Nil when the slot is shut, which is most of the time: an act somebody cannot
  # take is worse than no card at all. Optional is said out loud, because a card
  # headed "what to do next" reads as an instruction otherwise.
  def devlog
    return nil unless Devlog.open_for?(project)

    {
      title: "What to do next",
      body: "A devlog is open on this one. Optional, and worth " \
            "#{LedgerEntry::COIN_VALUES['devlogged']} coins if a reviewer approves it.",
      label: "Write a devlog",
      href: "#devlogs",
      variant: :secondary
    }
  end

  # A draft that can ship needs nothing said here: the ship button at the top of
  # the page is the act. Without both links there is no button, so this is.
  def add_links
    {
      title: "What to do next",
      body: "Add #{project.missing_to_ship.to_sentence} so a reviewer has something to open.",
      label: "Edit this submission",
      href: helpers.edit_project_path(project),
      variant: :primary
    }
  end

  def rework
    {
      title: "What to do next",
      body: "Fix what the reviewer asked for, then ship it again from the top of this page.",
      label: "Edit this submission",
      href: helpers.edit_project_path(project),
      variant: :primary
    }
  end

  # Somebody who aged out cannot start another, so the offer is what they can
  # still do: spend what this one earned.
  def another
    return spend unless project.user.can_start_projects?

    {
      title: "What to do next",
      body: project.approved? ? "This one is done. Start another." :
                                "Nothing to do while a reviewer has it.",
      label: "Start another submission",
      href: helpers.new_project_path,
      variant: project.approved? ? :primary : :secondary
    }
  end

  def spend
    {
      title: "What to do next",
      body: "You have aged out of the program, so there is nothing new to start. " \
            "What you earned is still yours to spend.",
      label: "Your inventory",
      href: helpers.inventory_path,
      variant: :secondary
    }
  end
end
