# frozen_string_literal: true

module StatsHelper
  def stat_percent(ratio) = ratio.nil? ? "—" : "#{(ratio * 100).round}%"

  def stat_duration(seconds) = seconds < 3600 ? "#{(seconds / 60.0).round}m" : "#{(seconds / 3600.0).round(1)}h"

  def stat_delta(figure)
    return "no earlier data" if figure.change.nil?

    sign = figure.change.positive? ? "+" : ""
    "#{sign}#{(figure.change * 100).round}% on the period before"
  end

  def stat_delta_tone(figure)
    return :neutral if figure.change.nil? || figure.change.zero?

    figure.change.positive? ? :green : :red
  end

  # Green when the figure meets its target, red when it misses; lower_is_better flips the comparison.
  def stat_target_tone(value, key, lower_is_better: false)
    return :neutral if value.nil?

    target = Stats::TARGETS.fetch(key)
    met = lower_is_better ? value <= target : value >= target
    met ? :green : :red
  end

  def stat_target_hint(key, percent: true)
    target = Stats::TARGETS.fetch(key)
    "target #{percent ? stat_percent(target) : target}"
  end

  def cohort_cell_class(ratio)
    level = if ratio.nil? || ratio.zero? then 0
    elsif ratio < 0.1 then 1
    elsif ratio < 0.25 then 2
    elsif ratio < 0.5 then 3
    else 4
    end
    "cohort-cell cohort-cell--#{level}"
  end
end
