# frozen_string_literal: true

class CircuitTickJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(circuit_id)
    Circuits::Tick.call(Circuit.find(circuit_id))
  end
end
