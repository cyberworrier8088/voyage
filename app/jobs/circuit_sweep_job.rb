# frozen_string_literal: true

# Closes ended weeks and re-settles pending ones for every active circuit, so a week is scored even
# when nobody opens the circuit page after it ends.
class CircuitSweepJob < ApplicationJob
  queue_as :default

  def perform
    Circuit.active.find_each { |circuit| Circuits::Tick.queue(circuit) }
  end
end
