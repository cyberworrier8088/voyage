# frozen_string_literal: true

class CircuitsController < ApplicationController
  include CurrentCircuit

  throttle to: 10, within: 1.minute, only: :join, by: -> { current_user.id }, with: -> { throttled_form }

  # Notifications and older links still point at /circuit; the page itself lives in the journal on /home.
  def show
    flash.keep
    redirect_to circuit_page_path
  end

  def create
    circuit = Circuit.form!(current_user, name: params.dig(:circuit, :name).to_s.strip)
    redirect_to circuit_page_path, notice: "#{circuit.name} is formed. Share the code #{circuit.join_code} to fill it."
  rescue Circuit::Refused => e
    redirect_to circuit_page_path, alert: e.message
  rescue ActiveRecord::RecordInvalid => e
    redirect_to circuit_page_path, alert: e.record.errors.full_messages.to_sentence
  end

  def join
    circuit = Circuit.join_by_code!(current_user, params[:code])
    redirect_to circuit_page_path, notice: "You're in #{circuit.name}. #{Circuit.needed_line(CircuitWeek.days_left_now, settings)}"
  rescue Circuit::Refused => e
    redirect_to circuit_page_path, alert: e.message
  end

  def destroy
    circuit = current_user.circuit
    deleting = circuit&.sole_member?(current_user)
    if circuit&.leave!(current_user)
      notice = deleting ? "Deleted #{circuit.name}." : "You left #{circuit.name}. Your coins from finished weeks stay yours."
      redirect_to circuit_page_path, notice: notice
    else
      redirect_to circuit_page_path, alert: "You're not in a circuit."
    end
  end
end
