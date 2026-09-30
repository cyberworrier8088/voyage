# frozen_string_literal: true

module Circuits
  # Everything a scheduler would otherwise do, queued when someone opens the circuit page: ended weeks
  # get closed, the current week exists, stale hours are refreshed and pending weeks get another look.
  class Tick
    THROTTLE = 5.minutes

    # Hackatime calls and settling run in CircuitTickJob so the page never waits on them.
    def self.queue(circuit)
      return unless Rails.cache.write("circuit-tick/#{circuit.id}", true, expires_in: THROTTLE, unless_exist: true)

      CircuitTickJob.perform_later(circuit.id)
    end

    def self.call(circuit)
      circuit.weeks.open.select(&:ended?).each { |week| Settle.close!(week) }

      week = circuit.current_week!
      week&.counted_members&.select(&:stale?)&.each { |member| Refresh.call(member) }

      circuit.weeks.pending
             .where(settled_at: nil).or(circuit.weeks.pending.where(settled_at: ...CircuitWeekMember::STALE_AFTER.ago))
             .each { |pending| Settle.call(pending) }

      week
    end
  end
end
