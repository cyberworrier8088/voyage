# frozen_string_literal: true

# The buyer's view of where an order is: placed, then fulfilled, rejected or refunded, with the date of each.
class OrderProgressComponent < Ui::BaseComponent
  STEPS = {
    placed: { glyph: "✓", glyph_class: "chip--gold", label: "Placed", label_class: "font-bold" },
    fulfilled: { glyph: "⚑", glyph_class: "chip--green", label: "Fulfilled", label_class: "font-bold" },
    refunded: { glyph: "↩", glyph_class: "chip--red", label: "Refunded", label_class: "font-bold" },
    rejected: { glyph: "✕", glyph_class: "chip--red", label: "Rejected", label_class: "font-bold" },
    cancelled: { glyph: "↩", glyph_class: "", label: "Cancelled by you", label_class: "font-bold" },
    pending: { glyph: "…", glyph_class: "order-progress__glyph--pending", label: "Awaiting fulfilment",
               label_class: "font-semibold text-ink-500" }
  }.freeze

  WAITING_LABELS = { "approved" => "Approved, awaiting fulfilment",
                     "awaiting_verification" => "Awaiting ID verification",
                     "on_hold" => "On hold for review" }.freeze

  def initialize(order:)
    @order = order
  end

  private

  attr_reader :order

  def steps
    @steps ||= [
      STEPS[:placed].merge(at: order.created_at, last: false),
      closing_step.merge(last: true)
    ]
  end

  def closing_step
    return STEPS[:fulfilled].merge(at: order.fulfilled_at, note: order.external_note.presence) if order.fulfilled?
    return STEPS[:refunded].merge(at: order.refunded_at, note: order.external_note.presence) if order.refunded?
    return STEPS[:rejected].merge(at: order.rejected_at, note: order.external_note.presence) if order.rejected?
    return STEPS[:cancelled].merge(at: order.cancelled_at) if order.cancelled?

    STEPS[:pending].merge(label: WAITING_LABELS.fetch(order.status, STEPS[:pending][:label]),
                          waiting_on: (order.status.to_sym if order.awaiting_verification? || order.on_hold?))
  end

  def verification_url = Rails.application.config.hack_club_auth.base_url
end
