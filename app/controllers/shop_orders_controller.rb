# frozen_string_literal: true

# Trusts nothing shown by ShopItemsController#show: region, price, stock and balance are all
# judged again inside the locked transaction in ShopOrder.place.
class ShopOrdersController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, name: "place", by: -> { current_user.id },
           with: -> { throttled_form }
  throttle to: 10, within: 1.minute, only: :cancel, name: "cancel", by: -> { current_user.id },
           with: -> { throttled_form }

  # A stable link for an order: the buyer lands on the inventory page it sits on, and a
  # fulfiller opening someone else's order lands on the fulfilment view instead.
  def show
    order = current_user.shop_orders.find_by(id: params[:id])

    if order
      redirect_to inventory_path(page: page_of(order), anchor: helpers.dom_id(order))
    elsif current_user.can_fulfil?
      redirect_to fulfilment_order_path(params[:id])
    else
      raise ActiveRecord::RecordNotFound
    end
  end

  def create
    item = ShopItem.listed_for(current_user).find(params[:item_id])
    region = params[:region].presence_in(ShopItemRegion::LABELS.keys)

    order = ShopOrder.place(user: current_user, item: item, region: region,
                            quantity: params[:quantity], option_value_ids: option_value_ids,
                            user_note: params[:user_note], shipping_address: params[:shipping_address],
                            shipping_address_id: params[:shipping_address_id],
                            expected_unit_coins: params[:expected_unit_coins],
                            expected_unit_gems: params[:expected_unit_gems])

    if order.persisted?
      ShopTransactionJob.perform_later(order.id)
      ShopAutoApproveJob.perform_later(order.id) if order.placed?
      if order.hold_reason == ShopOrder::NO_HACKATIME
        Notices.tutorial_stickers_held(order)
        finish_walkthrough!
        redirect_to overview_path, notice: "Stickers ordered! They'll ship once you link Hackatime."
        return
      end
      Notices.order_placed(order)
      if item.tutorial_reward?
        Notification.record!(user: current_user, kind: :delivery, subject: order,
                             title: "Your tutorial stickers are coming!",
                             body: if order.shipping_address.blank?
                                     Notices::ADD_ADDRESS
                                   else
                                     "We'll mail them to the address on your Hack Club Auth account."
                                   end,
                             path: shop_order_path(order))
        finish_walkthrough!
        redirect_to overview_path, notice: User::TUTORIAL_DONE_NOTICE
      elsif order.awaiting_verification?
        redirect_to placed_order_path(order),
                    notice: "Order ##{order.id} placed. It ships once Hack Club Auth verifies your identity."
      else
        redirect_to placed_order_path(order),
                    notice: "Order ##{order.id} placed!"
      end
    else
      message = order.errors.full_messages.to_sentence
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: turbo_stream.update("shop-order-error", helpers.dialog_error(message)),
                 status: :unprocessable_content
        end
        format.html { redirect_to shop_item_path(item, region: region), alert: message }
      end
    end
  end

  def cancel
    order = current_user.shop_orders.find(params[:id])

    message = if order.cancel!
      ShopTransactionJob.perform_later(order.id)
      { notice: order.reward? ? "Order ##{order.id} cancelled. You can claim the prize again." : "Order ##{order.id} cancelled. Its coins are back in your balance." }
    else
      { alert: "Order ##{order.id} can't be cancelled any more." }
    end

    # A redirect can't carry the #order anchor through a Turbo submit, so the Orders tab would close.
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [ turbo_stream.replace(order, partial: "inventory/order_rows", locals: { order: order.reload }),
                               turbo_stream.append_all("body", Ui::FlashComponent.new(message)) ]
      end
      format.html do
        redirect_to inventory_path(page: page_of(order), anchor: helpers.dom_id(order)), flash: message, status: :see_other
      end
    end
  end

  private

  # The form keys values by option id; a plain list is accepted too.
  def option_value_ids
    ids = params[:option_value_ids]
    ids.respond_to?(:values) ? ids.values : Array(ids)
  end

  # Turbo drops the #anchor from a form redirect, so the tabs controller reads ?show= to open the Orders tab.
  def placed_order_path(order) = inventory_path(page: page_of(order), show: helpers.dom_id(order))

  # Matches ShopOrder.newest_first, so the anchor is on the page the redirect lands on.
  def page_of(order)
    newer = current_user.shop_orders.where("(created_at, id) > (?, ?)", order.created_at, order.id).count
    newer / Paged::DEFAULT_PER + 1
  end
end
