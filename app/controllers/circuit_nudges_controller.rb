# frozen_string_literal: true

class CircuitNudgesController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, by: -> { current_user.id }, with: -> { throttled_form }

  def create
    week = current_user.circuit&.current_week!
    member = week&.members&.counted&.find_by(user_id: params[:recipient_id])
    return refuse("You can't nudge that person right now.") if member.nil? || member.user_id == current_user.id

    name = member.user.display_name
    return refuse("#{name} has already logged their hours this week.") unless member.state == :grey

    CircuitNudge.deliver!(sender: current_user, member: member)
    redirect_to members_tab_path, notice: "Nudged #{name}."
  rescue ActiveRecord::RecordNotUnique
    refuse("You already nudged #{name} today. Try again tomorrow.")
  end

  private

  def refuse(message) = redirect_to(members_tab_path, alert: message)

  def members_tab_path = overview_path(book: "circuit", show: "circuit-panel-members")
end
