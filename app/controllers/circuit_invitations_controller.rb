# frozen_string_literal: true

class CircuitInvitationsController < ApplicationController
  include CurrentCircuit

  throttle to: 10, within: 1.hour, only: :create, by: -> { current_user.id }, with: -> { throttled_form }

  def create
    circuit = current_user.circuit
    return redirect_to circuit_page_path, alert: "Form or join a circuit before inviting anyone." if circuit.nil?

    invitee = User.find_by(username: Usernames.normalize(params[:username]))
    return redirect_to circuit_page_path, alert: "No one has the username @#{params[:username].to_s.strip.delete_prefix('@')}. Check the spelling or send them the code." if invitee.nil?

    invitation = CircuitInvitation.invite!(circuit: circuit, inviter: current_user, invitee: invitee)
    redirect_to circuit_page_path, notice: "Invitation sent to #{invitation.invitee.display_name}. It's open for three days."
  rescue Circuit::Refused => e
    redirect_to circuit_page_path, alert: e.message
  end

  def accept
    invitation = current_user.circuit_invitations.find(params[:id])
    invitation.accept!(by: current_user)
    redirect_to circuit_page_path, notice: "You're in #{invitation.circuit.name}. " \
                                      "#{Circuit.needed_line(CircuitWeek.days_left_now, Setting.current)}"
  rescue Circuit::Refused => e
    redirect_to circuit_page_path, alert: e.message
  end

  def decline
    invitation = current_user.circuit_invitations.find(params[:id])
    invitation.decline!(by: current_user)
    redirect_to circuit_page_path, notice: "Invitation declined."
  end

  def destroy
    invitation = CircuitInvitation.find(params[:id])
    invitation.cancel!(by: current_user)
    redirect_to circuit_page_path, notice: "Invitation deleted."
  rescue Circuit::Refused => e
    redirect_to circuit_page_path, alert: e.message
  end
end
