# frozen_string_literal: true

class CircuitsController < ApplicationController
  def show
    @circuit = current_user.circuit
    @days_left = CircuitWeek.days_left_now
    @threshold_hours = settings.circuit_threshold_hours

    if @circuit
      @week = Circuits::Tick.call(@circuit)
      @members = @week ? @week.counted_members.to_a : []
      @past_weeks = @circuit.weeks.ended.newest_first.includes(members: :user).limit(12)
      @sent_invitations = @circuit.invitations.live.newest_first.includes(:invitee, :inviter)
    else
      # Recently lapsed invites stay listed as expired, so the person knows to ask for a new one.
      @received_invitations = current_user.circuit_invitations.pending.where(expires_at: 7.days.ago..)
                                          .newest_first.includes(:circuit, :inviter)
    end
  end

  def create
    circuit = Circuit.form!(current_user, name: params.dig(:circuit, :name).to_s.strip)
    redirect_to circuit_path, notice: "#{circuit.name} is formed. Share the code #{circuit.join_code} to fill it."
  rescue Circuit::Refused => e
    redirect_to circuit_path, alert: e.message
  rescue ActiveRecord::RecordInvalid => e
    redirect_to circuit_path, alert: e.record.errors.full_messages.to_sentence
  end

  def join
    circuit = Circuit.join_by_code!(current_user, params[:code])
    redirect_to circuit_path, notice: "You're in #{circuit.name}. #{Circuit.needed_line(CircuitWeek.days_left_now, settings)}"
  rescue Circuit::Refused => e
    redirect_to circuit_path, alert: e.message
  end

  def destroy
    circuit = current_user.circuit
    deleting = circuit&.sole_member?(current_user)
    if circuit&.leave!(current_user)
      notice = deleting ? "Deleted #{circuit.name}." : "You left #{circuit.name}. Your coins from finished weeks stay yours."
      redirect_to circuit_path, notice: notice
    else
      redirect_to circuit_path, alert: "You're not in a circuit."
    end
  end
end
