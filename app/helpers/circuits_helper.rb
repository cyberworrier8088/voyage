# frozen_string_literal: true

module CircuitsHelper
  WEEK_STATES = {
    "open" => [ "In progress", :neutral ],
    "pending" => [ "Waiting on reviews", :sky ],
    "completed" => [ "Completed", :green ],
    "missed" => [ "Missed", :red ]
  }.freeze

  def circuit_week_badge(week)
    label, tone = WEEK_STATES.fetch(week.status)
    render Ui::BadgeComponent.new(label, tone: tone)
  end

  def circuit_member_dots(week)
    dots = week.members.sort_by(&:id).map do |member|
      tag.span(class: "ring__dot ring__dot--#{member.state}",
               title: "#{member.user.display_name}: #{member.state == :left ? 'left' : member.state}")
    end
    tag.span(safe_join(dots), class: "ring__dots", aria: { hidden: true })
  end

  def circuit_members_sentence(week)
    week.members.sort_by(&:id).map do |member|
      "#{member.user.display_name} #{member.state == :left ? 'left' : member.state}"
    end.to_sentence
  end
end
