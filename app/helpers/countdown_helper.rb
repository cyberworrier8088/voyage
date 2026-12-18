# frozen_string_literal: true

module CountdownHelper
  # "3d 4h" from a day up, "4h 19m" under a day, "19m" under an hour. countdown_controller.js formats the same way.
  def countdown_text(at, now: Time.current)
    minutes = [ ((at - now) / 60).ceil, 0 ].max
    days, rest = minutes.divmod(1440)
    hours, mins = rest.divmod(60)

    return "#{days}d #{hours}h" if days.positive?
    return "#{hours}h #{mins}m" if hours.positive?

    "#{mins}m"
  end

  def utc_offset_label(zone)
    offset = Time.find_zone!(zone).now.utc_offset
    return "UTC" if offset.zero?

    hours, minutes = (offset.abs / 60).divmod(60)
    "UTC#{offset.negative? ? '-' : '+'}#{hours}#{format(':%02d', minutes) if minutes.positive?}"
  end

  def reset_line(at, zone:)
    countdown = tag.time(countdown_text(at), datetime: at.iso8601,
                                             data: { controller: "countdown", countdown_at_value: at.iso8601 })
    safe_join([ "Resets in ", countdown, " (#{utc_offset_label(zone)})" ])
  end

  def reset_hint(at, zone:, id:, label:)
    render(Ui::HintComponent.new(label: label, id: id, class: "hint--reset")) { reset_line(at, zone: zone) }
  end
end
