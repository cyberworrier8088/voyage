# frozen_string_literal: true

# The one thing to do next, computed across the whole account rather than a
# single submission. Always exactly one act with a button, never a list.
class NextStepComponent < Ui::BaseComponent
  def initialize(user:, locked: false, **options)
    @user = user
    @locked = locked
    @options = options
  end

  private

  attr_reader :user

  # Priority: closest to done wins. Rejected work comes first since it's most likely to stall.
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

  # Below this line all suggestions start new work, which an aged-out user can't do.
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
