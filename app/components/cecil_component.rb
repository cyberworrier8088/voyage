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
    @message ||= verdict || rejection || streak_at_risk || devlog_due || caught_up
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

  def caught_up
    Message.new(line: "Nothing to do right now. I'll be here with my book if you need me.")
  end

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
