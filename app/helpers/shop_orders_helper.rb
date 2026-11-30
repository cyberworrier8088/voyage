# frozen_string_literal: true

module ShopOrdersHelper
  ORDER_STATUS_TONES = { "placed" => :gold, "approved" => :sky, "awaiting_verification" => :grape,
                         "on_hold" => :pink, "fulfilled" => :green, "rejected" => :red,
                         "refunded" => :red, "cancelled" => :neutral }.freeze

  def buyer_id_badge(user)
    label, tone =
      if user.id_verified? then [ "Verified", :green ]
      elsif user.verification_pending? then [ "Pending", :gold ]
      elsif user.verification_ineligible? then [ "Ineligible", :red ]
      else [ "Not submitted", :neutral ]
      end
    render Ui::BadgeComponent.new(label, tone: tone)
  end

  def order_status_badge(order)
    render Ui::BadgeComponent.new(ShopOrder::STATUS_LABELS.fetch(order.status),
                                  tone: ORDER_STATUS_TONES.fetch(order.status))
  end

  # The buyer's inventory filters group the statuses into open, fulfilled and returned.
  def order_filter_group(order)
    return "placed" if order.status.in?(ShopOrder::OPEN_STATUSES)

    order.fulfilled? ? "fulfilled" : "refunded"
  end

  def order_status_filters = { "" => "To ship", "all" => "All" }.merge(ShopOrder::STATUS_LABELS)
end
