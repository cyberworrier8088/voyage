# frozen_string_literal: true

class CecilComponent < Ui::BaseComponent
  SPRITE = "/figures/cecil-front.gif"

  Message = Data.define(:line, :label, :href, :variant, :chest) do
    def initialize(line:, label: nil, href: nil, variant: :primary, chest: nil) = super
  end

  def initialize(user:)
    @user = user
  end

  private

  attr_reader :user

  def message
    @message ||= verdict || rejection || streak_at_risk || devlog_due ||
                 tutorial_stickers || first_real_project || draft_waiting || campaign_to_start || idle
  end

  def verdict
    note = unread_reviews.find { |n| n.payload["verdict"] == "approved" }
    return unless note

    Message.new(label: "Open chest", variant: :gold, chest: note,
                line: "Good news! A project got approved. There's a chest of coins with your name on it.")
  end

  def rejection
    note = unread_reviews.find { |n| n.payload["verdict"] == "rejected" }
    return unless note

    Message.new(label: "View project", href: note.path, variant: :secondary,
                line: "#{note.subject.title} was rejected. The reviewer left a note, so have a read when you can.")
  end

  def streak_at_risk
    return if user.streak_days.zero? || user.activity_days.exists?(on: user.today)

    Message.new(label: "Go to projects", href: helpers.projects_path, variant: :leaf,
                line: "Your #{user.streak_days}-day streak is on the line. Nothing tracked yet today!")
  end

  def devlog_due
    project = user.projects.kept.real.select(&:devloggable?)
                  .map { |p| [ p, Devlog.seconds_since_last(p) ] }
                  .select { |_, seconds| seconds >= Devlog.interval_seconds }
                  .max_by(&:last)
    return unless project

    project, seconds = project
    Message.new(label: "Write devlog", href: helpers.project_path(project, anchor: "devlog"),
                line: "You've tracked #{hours(seconds)} on #{project.title} since your last devlog. Time to write one?")
  end

  def tutorial_stickers
    return unless user.tutorial_reward_available? && ShopItem.listed.exists?(tutorial_reward: true)

    Message.new(label: "Go to shop", href: helpers.shop_path,
                line: "Your tutorial stickers are waiting in the shop. Go grab them!")
  end

  def first_real_project
    return if real_projects.any? || !user.can_start_projects?

    Message.new(label: "New project", href: helpers.new_project_path,
                line: "The tutorial's done, so it's time to start your first real project. What will you build?")
  end

  def draft_waiting
    project = real_projects.find(&:draft?)
    return unless project

    Message.new(label: "Open project", href: helpers.project_path(project), variant: :secondary,
                line: "#{project.title} is still a draft. Keep building, then ship it when it's demoable!")
  end

  def campaign_to_start
    return if user.campaign_enrollments.active.exists?

    campaign = Campaign.published.order(:region_id).first
    return unless campaign

    Message.new(label: "See #{campaign.region_name}", href: helpers.map_region_path(campaign.region_id), variant: :secondary,
                line: "You're not on a campaign yet. #{campaign.region_name} has one, and finishing it earns #{campaign.reward_item&.name || 'a reward'}.")
  end

  def idle
    line = if real_projects.any?(&:submitted?)
      "Your project's in the review queue. Why not go fishing at the jetty while you wait?"
    else
      "Nothing urgent today. You could start another project, or come fishing at the jetty with me."
    end
    Message.new(line:, label: "Go fishing", href: helpers.map_region_path("fishing"), variant: :sky)
  end

  def real_projects = @real_projects ||= user.projects.kept.real.newest_first.to_a

  def unread_reviews
    @unread_reviews ||= user.notifications.unread.review.newest_first.includes(:subject).select(&:showable?)
  end

  def hours(seconds)
    hours = (seconds / 3600.0).round(1)
    "#{hours % 1 == 0 ? hours.to_i : hours}h"
  end

  def chest_data(note)
    { title: note.title, verdict: note.payload["verdict"], coins: note.payload["coins"].to_i,
      paid: note.payload["paid"] ? 1 : 0, hours: note.payload["hours"].to_f, gem: note.payload["gem"] ? 1 : 0,
      note: note.body, href: note.path, action: "cecil#chest" }
  end
end
