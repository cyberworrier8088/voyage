# frozen_string_literal: true

class CampaignPanelComponent < Ui::BaseComponent
  include CampaignStepStates

  # children: step rows inside a :path band, or Columns inside a :fork band.
  Row = Data.define(:kind, :steps, :state, :number, :children) do
    def initialize(children: [], **) = super
  end

  Column = Data.define(:path, :rows)

  ACTIONS = {
    "ship_project" => [ "Open projects", :projects_path ],
    "write_devlogs" => [ "Open projects", :projects_path ],
    "comment_on_project" => [ "Open feed", :feed_path ],
    "comment_on_profile" => [ "Open feed", :feed_path ],
    "follow_user" => [ "Open feed", :feed_path ],
    "follow_project" => [ "Open feed", :feed_path ],
    "mutual_follow" => [ "Open feed", :feed_path ],
    "leave_guestbook_sticker" => [ "Open feed", :feed_path ],
    "circuit_streak" => [ "Open circuit", :circuit_path ]
  }.freeze

  FINISH_STATUS = { ahead: "Finish to earn", claimed: "Earned", declined: "Declined" }.freeze

  SWITCH_CONFIRMATION = "Switch to %{path}? You can't switch paths again once you finish any step on one."

  def self.status_badge(enrollment)
    return [ "Completed", :green ] if enrollment&.completed?
    return [ "Paused", :neutral ] if enrollment&.parked?

    [ "Choose a path", :grape ] if enrollment&.active? && enrollment.at_fork?
  end

  # Before starting, or while another campaign is active, the description sits in the panel; otherwise it is behind the info button.
  def self.introducing?(enrollment) = enrollment.nil? || enrollment.parked?

  def initialize(campaign:, enrollment:, active_enrollment:, crowds:)
    @campaign = campaign
    @enrollment = enrollment
    @active_enrollment = active_enrollment
    @crowds = crowds
  end

  private

  attr_reader :campaign, :enrollment, :active_enrollment, :crowds

  def introducing? = self.class.introducing?(enrollment)

  def title_shown
    !campaign.title.to_s.strip.casecmp?(campaign.region_name)
  end

  def finishers = crowds.finished(campaign)

  def choosers = crowds.at_fork(campaign)

  def users_on(step) = crowds.on_step(step)

  def elsewhere
    active_enrollment if active_enrollment && active_enrollment.campaign_id != campaign.id
  end

  def switch_confirmation
    return nil unless elsewhere

    "Switching campaigns saves your progress."
  end

  def bonus_summary
    parts = []
    parts << pluralize(campaign.gem_reward, "gem") if campaign.gem_reward.positive?
    parts << "the #{campaign.badge_name} badge" if campaign.badge_name.present?
    parts.to_sentence
  end

  def at_fork? = enrollment&.active? && enrollment.at_fork?

  def active? = enrollment&.active?

  def steering? = active? && enrollment.path.present? && !enrollment.path_locked?

  def other_paths = campaign.paths.reject { |path| path == enrollment.path }

  def rows
    @rows ||= begin
      number = 0
      single = ->(step) do
        Row.new(kind: :step, steps: [ step ], state: state_of(step), number: (number += 1 unless step.prize?))
      end

      list = campaign.steps_before_fork.map(&single)
      if campaign.forked?
        if enrollment&.path
          children = campaign.steps_on(enrollment.path).map(&single)
          state = children.all? { |child| child.state == :done } ? :done : :ahead
          list << Row.new(kind: :path, steps: [], state: state, number: nil, children: children)
        else
          start = number
          columns = campaign.paths.map do |path|
            number = start
            Column.new(path: path, rows: campaign.steps_on(path).map(&single))
          end
          number = start + columns.map { |column| column.rows.count(&:number) }.max.to_i
          list << Row.new(kind: :fork, steps: [], state: at_fork? ? :current : :ahead, number: nil, children: columns)
        end
      end
      list.concat(campaign.steps_after_fork.map(&single))
      list << Row.new(kind: :finish, steps: [], state: enrollment&.completed? ? :done : :ahead, number: nil)
    end
  end

  def row_index(row)
    case row.kind
    when :finish then "finish"
    when :fork, :path then "fork"
    else row.steps.map(&:id).join(" ")
    end
  end

  def row_classes(row)
    css = [ "campaign-steps__item", "campaign-steps__item--#{row.state.to_s.dasherize}" ]
    css << "campaign-steps__item--prize" if row.steps.any? && row.steps.all?(&:prize?)
    css << "campaign-steps__item--finish" if row.kind == :finish
    css << "campaign-steps__band" if row.kind.in?(%i[fork path])
    css.join(" ")
  end

  def label(row)
    case row.kind
    when :finish then "Finish"
    else row.steps.first.descriptor
    end
  end

  def crowd(row)
    case row.kind
    when :finish then finishers
    when :step then users_on(row.steps.first) unless row.steps.first.prize?
    end
  end

  def meter?(row)
    row.kind == :step && row.state == :current && counted?(row.steps.first)
  end

  def mark(row)
    return icon(:star) if row.kind == :finish
    return icon(:flag) if row.kind.in?(%i[fork path])
    return icon(:chest) if row.steps.any? && row.steps.all?(&:prize?)
    return icon(:check) if row.state == :done

    row.number
  end

  def icon(name) = render(Ui::IconComponent.new(name))

  def meta(row)
    case row.kind
    when :step
      step = row.steps.first
      if step.prize?
        prize_status(step)
      elsif row.state == :current
        "#{progress_on(step)} of #{step.requirement}" if counted?(step)
      else
        rewards(step).first&.first
      end
    end
  end

  def completions
    @completions ||= enrollment ? enrollment.step_completions.includes(campaign_step: :prize_item).order(:created_at).to_a : []
  end

  def prize_status(step)
    completion = completions.find { |c| c.campaign_step_id == step.id }
    return nil unless completion && step.prize_item_id

    { pending: "ready", claimed: "claimed", declined: "declined" }.fetch(completion.reward_state)
  end

  def pending_prizes = completions.select(&:reward_pending?)

  def address_missing? = !helpers.current_user&.address_on_file?

  # The newest finished step's lore stays at the top of the side column until another finished step replaces it.
  def latest_lore
    return @latest_lore if defined?(@latest_lore)

    @latest_lore = completions.reverse_each.map(&:campaign_step).find { |step| step.lore_after.present? }&.lore_after
  end

  # The side column already shows this step's card, so its row only adds the crowd.
  def carded?(row)
    row.kind == :step && active? && !at_fork? && row.steps.first == current_step
  end

  # Badges in a row's details, minus the one its meta already shows.
  def detail_rewards(row, step)
    shown = meta(row)
    rewards(step).reject { |label, _| label == shown }
  end

  def has_details?(row)
    case row.kind
    when :finish then finishers.any? || campaign.reward_item.present? || bonus_summary.present?
    else
      step = row.steps.first
      return users_on(step).any? if carded?(row)

      (row.state == :done && step.lore_after.present?) || step_detail(step, row.state).present? ||
        detail_rewards(row, step).any? || users_on(step).any?
    end
  end

  def step_detail(step, state)
    count = if counted?(step)
      state == :ahead ? "#{step.requirement} needed" : "#{progress_on(step)} of #{step.requirement}"
    end
    size = "#{step.min_members}+ people" if step.circuit_streak?
    [ kind_hint(step), size, count ].compact.join(", ")
  end

  def rewards(step)
    return [] if step.prize?

    list = []
    list << [ "+#{step.coins} coins", :gold ] if step.coins.positive?
    list << [ "+#{pluralize(step.gems, 'gem')}", :grape ] if step.gems.positive?
    step.prize_names.each { |name| list << [ name, :sky ] }
    list
  end

  def action_for(step)
    label, route = ACTIONS[step.kind]
    [ label, helpers.public_send(route) ] if label
  end

  def finish_state
    return :pending if enrollment&.reward_pending?
    return :claimed if enrollment&.reward_order
    return :declined if enrollment&.completed?

    :ahead
  end
end
