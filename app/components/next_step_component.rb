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

    @act ||= tutorial ||
             claim_stickers ||
             connect_hackatime ||
             rejected_project&.then { |p| rework(p) } ||
             draft_project&.then { |p| finish(p) } ||
             aged_out_wait ||
             first_submission ||
             waiting ||
             another
  end

  def projects = @projects ||= user.projects.real.newest_first.to_a

  def rejected_project = projects.find(&:rejected?)
  def draft_project = projects.find(&:draft?)
  def in_review? = projects.any?(&:submitted?)

  def tutorial
    return nil unless user.can_start_projects?

    project = user.tutorial_project
    if project.nil?
      return nil unless user.needs_tutorial_project?

      { body: "Finish the two-minute tutorial to earn your first coins and a free sticker pack.",
        label: "Start the tutorial", href: helpers.new_project_path, variant: :primary }
    elsif project.draft?
      { body: "Your practice project is ready. Press Ship to finish the tutorial.",
        label: "Finish the tutorial", href: helpers.project_path(project), variant: :primary }
    end
  end

  def claim_stickers
    return nil unless user.tutorial_reward_available? && ShopItem.listed.exists?(tutorial_reward: true)

    { body: "You finished the tutorial. Your free sticker pack is waiting in the shop.",
      label: "Claim stickers", href: helpers.shop_path, variant: :primary }
  end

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

    if user.tutorial_reward_claimed?
      return new_project(:primary).merge(
        body: "Stickers are on the way. Now pick something you want to build and start your first real project.",
        label: "Start a project")
    end

    new_project(:primary)
  end

  def waiting
    return nil unless in_review?

    position = projects.find(&:submitted?).review_queue_position
    body = "#{helpers.pluralize(projects.count(&:submitted?), 'project')} in review."
    body += " The newest one is #{position.ordinalize} in queue." if position
    new_project(:secondary).merge(body: body)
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
