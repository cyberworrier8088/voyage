# frozen_string_literal: true

# The one thing to do next, computed from the whole account rather than from a
# single submission.
#
# A submission's own page says nothing about what to do next, because the
# status strip and the history already say where it stands. This is the home
# page's version: somebody has just arrived on the map with several submissions
# in several states and no particular one in mind, and the map has to pick.
#
# Exactly one act, always, and it is a button. Three suggestions of equal
# weight is a decision to make rather than a thing to do, and a paragraph with
# nothing to press is a dead end that ends the visit.
class NextStepComponent < Ui::BaseComponent
  def initialize(user:, locked: false, **options)
    @user = user
    @locked = locked
    @options = options
  end

  private

  attr_reader :user

  # Ordered by what is most nearly finished, so the act on offer is the one
  # closest to being done rather than the one that starts the most work.
  # Rejected first: that is somebody's work sitting stalled, and it is the
  # state most likely to end their participation if nothing points at it.
  def act
    return @act ||= locked_wait if @locked

    @act ||= rejected_project&.then { |p| rework(p) } ||
             draft_project&.then { |p| finish(p) } ||
             aged_out_wait ||
             first_submission ||
             waiting ||
             another
  end

  def projects = @projects ||= user.projects.newest_first.to_a

  def rejected_project = projects.find(&:rejected?)
  def draft_project = projects.find(&:draft?)
  def in_review? = projects.any?(&:submitted?)

  def rework(project)
    {
      body: "#{project.title} was rejected. Fix what the reviewer said, then submit it again.",
      label: "Open #{project.title}",
      href: helpers.project_path(project),
      variant: :primary
    }
  end

  # The devlog line is on the draft card rather than a card of its own: the act
  # is on the submission's page either way, so this is the same button with one
  # more reason to press it.
  def finish(project)
    body = if Devlog.open_for?(project)
      "#{project.title} is still a draft. You can post an update, or submit it when you're ready."
    else
      "#{project.title} is still a draft. Submit it when you're ready."
    end

    {
      body: body,
      label: "Finish #{project.title}",
      href: helpers.project_path(project),
      variant: :primary
    }
  end

  def first_submission
    return nil if projects.any?

    {
      body: "Nothing started yet. Begin with whatever you are building.",
      label: "Start a submission",
      href: helpers.new_project_path,
      variant: :primary
    }
  end

  # Everything is with the reviewers. There is genuinely nothing to do on any
  # of them, and saying so is better than inventing an errand.
  def waiting
    return nil unless in_review?

    {
      body: "Everything you have is with the reviewers. Start something new while you wait.",
      label: "Start another submission",
      href: helpers.new_project_path,
      variant: :secondary
    }
  end

  def another
    {
      body: "All caught up. Start another project to earn more coins.",
      label: "Start another submission",
      href: helpers.new_project_path,
      variant: :primary
    }
  end

  # Everything above this line is work already in hand, which somebody who aged
  # out is still welcome to finish. Everything below it starts something new,
  # which they cannot, so the offer stops here and says so instead of pointing
  # at a button that will turn them away.
  def aged_out_wait
    return nil if user.can_start_projects?

    {
      body: "You're over 18, so you can't start new projects. " \
            "You can still finish what you started and spend your coins.",
      label: "Your inventory",
      href: helpers.inventory_path,
      variant: :secondary
    }
  end

  # A locked round is the one case with nothing to offer at all: starting a
  # submission is refused and shipping one is too. Pointing at a button that
  # will turn somebody away is worse than a sentence that tells them now.
  def locked_wait
    {
      body: Setting.current.default_locked_message,
      label: "Your submissions",
      href: helpers.projects_path,
      variant: :secondary
    }
  end

  def wrapper_attrs = merge_attrs("next-step", @options)
end
