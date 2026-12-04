# frozen_string_literal: true

class CecilComponent < Ui::BaseComponent
  KINDS = %i[
    approved_review rejected_review streak_at_risk devlog_due tutorial tutorial_stickers first_project
    connect_hackatime draft aged_out in_review campaign fishing
  ].freeze

  NEW_PROJECT_KINDS = %i[tutorial first_project in_review].freeze

  VARIANTS = { approved_review: :gold, streak_at_risk: :leaf, rejected_review: :secondary, draft: :secondary,
               campaign: :secondary, fishing: :sky }.freeze

  def initialize(user:, locked: false)
    @user = user
    @locked = locked
  end

  private

  attr_reader :user

  def step = @step ||= NextStep.new(user).first(@locked ? KINDS - NEW_PROJECT_KINDS : KINDS)

  def variant = VARIANTS.fetch(step.kind, :primary)

  def line
    case step.kind
    when :approved_review
      "#{step.subject.subject&.title&.truncate(60) || 'A project'} was approved. There's a chest of coins with your name on it."
    when :streak_at_risk
      "Your #{step.subject}-day streak is on the line. Nothing tracked yet today!"
    when :devlog_due
      project, seconds = step.subject
      "You've tracked #{hours(seconds)} on #{project.title} since your last devlog. Time to write one?"
    when :tutorial_stickers
      "Your tutorial stickers are waiting in the shop. Go grab them!"
    when :first_project
      "It's time to start your first real project. What will you build?"
    when :rejected_review
      "#{step.subject.title} was rejected. The reviewer left a note."
    when :draft
      "#{step.subject.title} is still a draft. Keep building, then ship it when it's demoable!"
    when :campaign
      "You're not on a campaign yet. If you start #{step.subject.region_name}, you could earn #{step.subject.reward_item&.name || 'a reward'}!"
    when :fishing
      "Nothing urgent today. You could start another project, or come fishing at the jetty with me."
    else
      step.body
    end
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
