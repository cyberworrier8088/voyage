# frozen_string_literal: true

module ReviewPayoutsHelper
  def money(cents) = number_to_currency(cents / 100.0, unit: "$")

  def payout_breakdown(payout)
    parts = payout.parts
    over_hours = (payout.seconds / 3600.0 - ReviewPayout::FREE_HOURS).round(1)
    [
      "#{money(parts[:base])} base",
      ("#{money(parts[:devlogs])} for #{pluralize(payout.devlog_count, 'devlog')}" if parts[:devlogs].positive?),
      ("#{money(parts[:hours])} for #{over_hours} h over #{ReviewPayout::FREE_HOURS}" if parts[:hours].positive?)
    ].compact.join(" + ").then do |text|
      parts.values.sum > ReviewPayout::CAP_CENTS ? "#{text}, capped at #{money(ReviewPayout::CAP_CENTS)}" : text
    end
  end

  def pay_scheme_summary
    rate = ReviewPayout.spot_check_rate
    [
      "Each decision pays #{money(ReviewPayout::BASE_CENTS)} plus #{money(ReviewPayout::DEVLOG_CENTS)} per devlog " \
      "plus #{money(ReviewPayout::HOUR_CENTS)} per tracked hour over #{ReviewPayout::FREE_HOURS}, " \
      "capped at #{money(ReviewPayout::CAP_CENTS)}.",
      "A reship is paid only on devlogs and hours added since the previous ship.",
      "A rejection for fraud pays the #{money(ReviewPayout::BASE_CENTS)} base only.",
      "Approvals are held until the fraud check finishes.",
      ("About 1 in #{(1 / rate).round} are also held for an admin spot-check." if rate.positive?),
      "A failed spot-check or a reverted approval pays nothing."
    ].compact.join(" ")
  end
end
