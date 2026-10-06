# frozen_string_literal: true

class NextStepComponent < Ui::BaseComponent
  def initialize(user:, locked: false, **options)
    @user = user
    @locked = locked
    @options = options
  end

  private

  attr_reader :user

  def act
    return @act ||= locked_wait if @locked

    @act ||= connect_hackatime ||
             rejected_project&.then { |p| rework(p) } ||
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

  def connect_hackatime
    return nil if user.hackatime_connected? || !user.can_start_projects?

    {
      body: "Connect Hackatime so your coding time counts. Without it, nothing you build can earn coins.",
      label: "Connect Hackatime",
      variant: :primary,
      **helpers.provider_button_options("hackatime")
    }
  end

  def rework(project)
    {
      body: "#{project.title} was rejected. Fix it and ship it again!",
      label: "Open #{project.title}",
      href: helpers.project_path(project),
      variant: :primary
    }
  end

  def finish(project)
    body = if Devlog.open_for?(project)
      "#{project.title} is still a draft! You can still post a devlog :)"
    else
      "#{project.title} is still a draft."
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

    new_project(:primary)
  end

  def waiting
    return nil unless in_review?

    new_project(:secondary).merge(body: "#{projects.count(&:submitted?)} in review")
  end

  def another = new_project(:primary)

  def new_project(variant)
    { label: "New project", icon: :plus, href: helpers.new_project_path, variant: variant }
  end

  def projects_summary
    projects.empty? ? "No projects yet" : helpers.pluralize(projects.size, "project")
  end

  def aged_out_wait
    return nil if user.can_start_projects?

    {
      body: "You're over 18, so you can't start new projects. " \
            "You can finish what you started and spend your coins.",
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
