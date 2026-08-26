# frozen_string_literal: true

# The till's other half. ShopItemsController#show is the confirmation this
# action trusts nothing but re-checks: region, price, stock and balance are
# all judged again inside the locked transaction in ShopOrder.place.
class ShopOrdersController < ApplicationController
  def create
    item = ShopItem.find(params[:item_id])
    region = params[:region].presence_in(ShopItemRegion::LABELS.keys)

    order = ShopOrder.place(user: current_user, item: item, region: region,
                            quantity: params[:quantity], option_value_ids: params[:option_value_ids],
                            user_note: params[:user_note],
                            expected_unit_coins: params[:expected_unit_coins],
                            expected_unit_gems: params[:expected_unit_gems])

    if order.persisted?
      ShopTransactionJob.perform_later(order.id)
      # The DM is the receipt that survives the flash; both carry the order
      # number, because that number is what support will ask for.
      Notices.order_placed(order)
      redirect_to shop_path,
                  notice: "Order ##{order.id} placed. #{order.item_name} ships once it's fulfilled."
    else
      redirect_to shop_item_path(item, region: region),
                  alert: order.errors.full_messages.to_sentence
    end
  end
end
