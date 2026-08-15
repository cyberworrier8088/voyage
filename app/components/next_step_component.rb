# frozen_string_literal: true

# The one thing to do next, computed from the whole account rather than from a
# single submission.
#
# NextActComponent answers the same question on a submission's own page, where
# the subject is obvious. This is the overworld's version: somebody has just
# arrived on the map with several submissions in several states and no
# particular one in mind, and the map has to pick.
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
  # Sent back first: that is somebody's work sitting stalled, and it is the
  # state most likely to end their participation if nothing points at it.
  def act
    return @act ||= locked_wait if @locked

    @act ||= rejected_project&.then { |p| rework(p) } ||
             draft_project&.then { |p| finish(p) } ||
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
      body: "#{project.title} came back with a note on it. Change what the reviewer asked for, " \
            "then ship it again.",
      label: "Open #{project.title}",
      href: helpers.project_path(project),
      variant: :primary
    }
  end

  def finish(project)
    {
      body: "#{project.title} is still a draft. Nobody sees it until you hand it in.",
      label: "Finish #{project.title}",
      href: helpers.project_path(project),
      variant: :primary
    }
  end

  def first_submission
    return nil if projects.any?

    {
      body: "Nothing on the books yet. Start with whatever you are already building.",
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
      body: "Everything you have is with the reviewers. Nothing to do on those, so the next one " \
            "is the only thing in your hands.",
      label: "Start another submission",
      href: helpers.new_project_path,
      variant: :secondary
    }
  end

  def another
    {
      body: "All caught up. The next one is where the next advance comes from.",
      label: "Start another submission",
      href: helpers.new_project_path,
      variant: :primary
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
