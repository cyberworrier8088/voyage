# frozen_string_literal: true

class CircuitInvitation < ApplicationRecord
  EXPIRY = 3.days

  belongs_to :circuit
  belongs_to :inviter, class_name: "User"
  belongs_to :invitee, class_name: "User"

  enum :status, { pending: 0, accepted: 1, declined: 2, cancelled: 3 }, validate: true

  validates :expires_at, presence: true

  scope :live, -> { pending.where("expires_at > ?", Time.current) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def self.invite!(circuit:, inviter:, invitee:)
    raise Circuit::Refused, "Only a member can invite people." unless circuit.member?(inviter)
    raise Circuit::Refused, "You can't invite yourself." if invitee == inviter
    raise Circuit::Refused, "#{invitee.display_name} is already in a circuit." if invitee.circuit
    raise Circuit::Refused, "This circuit is full: #{Circuit::MAX_SIZE} is the most it holds." if circuit.full?

    # Re-inviting, or deleting the circuit and forming a new one, would otherwise send a DM and an email each round.
    notify = !where(invitee: invitee, created_at: EXPIRY.ago..)
      .and(where(circuit: circuit).or(where(inviter: inviter))).exists?

    invitation = transaction do
      # A lapsed invite to the same person is closed off so a fresh one can go out.
      circuit.invitations.pending.where(invitee: invitee).where(expires_at: ..Time.current).update_all(status: :cancelled)
      circuit.invitations.create!(inviter: inviter, invitee: invitee, expires_at: EXPIRY.from_now)
    end
    return invitation unless notify

    Notification.record!(
      user: invitee, kind: :circuit, subject: circuit,
      title: "#{inviter.display_name} invited you to #{circuit.name}",
      body: "When everyone in a circuit logs #{Setting.current.circuit_threshold_hours}h a week, everyone gets paid.",
      path: Notification.routes.circuit_path
    )
    Notices.circuit_invited(invitation)
    invitation
  rescue ActiveRecord::RecordNotUnique
    raise Circuit::Refused, "#{invitee.display_name} already has an invitation waiting."
  end

  def expired? = pending? && expires_at <= Time.current

  def live? = pending? && !expired?

  def accept!(by:)
    raise Circuit::Refused, "That invitation isn't yours." unless by == invitee
    raise Circuit::Refused, "That invitation has expired. Ask for a new one, or join with the code." if expired?
    raise Circuit::Refused, "That invitation is no longer open." unless pending?

    transaction do
      circuit.admit!(invitee)
      update!(status: :accepted)
    end
    Notices.circuit_invitation_answered(self)
  end

  def decline!(by:)
    raise Circuit::Refused, "That invitation isn't yours." unless by == invitee
    return unless pending?

    update!(status: :declined)
    Notices.circuit_invitation_answered(self)
  end

  def cancel!(by:)
    raise Circuit::Refused, "Only a member can delete an invitation." unless circuit.member?(by)

    update!(status: :cancelled) if pending?
  end
end
