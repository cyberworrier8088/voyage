# frozen_string_literal: true

module Circuits
  # Everything a scheduler would otherwise do, run when someone opens the circuit page: ended weeks
  # get closed, the current week exists, stale hours are refreshed and pending weeks get another look.
  class Tick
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
