# frozen_string_literal: true

module Fulfilment
  # The fulfilment dashboard: the whole order book, and one page per order
  # carrying everything the person at the post desk needs (the buyer, their
  # address and phone, the options as chosen, and where to buy the item in
  # that region).
  #
  # Not under Admin::BaseController on purpose: the fulfiller role can open
  # this and nothing else on the staff side. Admins can open it too, the same
  # way they can review.
  class OrdersController < ApplicationController
    before_action :require_fulfiller!
    before_action :set_order, except: :index

    def index
      orders = ShopOrder.newest_first.includes(:user, :shop_item)
      orders = orders.where(status: params[:status]) if params[:status].in?(%w[placed fulfilled refunded])
      orders = orders.where(shop_item_id: params[:shop_item_id]) if params[:shop_item_id].present?
      orders = orders.where(user_id: params[:user_id]) if params[:user_id].present?

      if params[:q].present?
        # Item name off the order's own snapshot, not the catalogue, so a
        # search still finds an order after the item was renamed.
        orders = orders.references(:user).where(
          "shop_orders.item_name ILIKE :t OR users.email ILIKE :t OR users.name ILIKE :t OR " \
          "users.username ILIKE :t OR users.character_name ILIKE :t OR users.slack_id ILIKE :t",
          t: search_term(params[:q])
        )
      end

      @orders = paginate(orders)
      @shop_items = ShopItem.order(:name)
      @filtered_user = User.find_by(id: params[:user_id]) if params[:user_id].present?
    end

    def show
      # The sources for the region the order was placed in: the vendor links
      # the price came from, which is where this order gets bought.
      @sources = @order.shop_item.shop_item_sources.select { |s| s.region == @order.region }
      @region_row = @order.shop_item.region_row(@order.region)
    end

    # The internal note. The buyer never sees this one.
    def update
      if @order.update(params.expect(shop_order: [ :admin_note ]))
        redirect_to fulfilment_order_path(@order), notice: "Note saved."
      else
        redirect_to fulfilment_order_path(@order),
                    alert: @order.errors.full_messages.to_sentence
      end
    end

    def fulfil
      note = params.expect(shop_order: [ :external_note ])[:external_note]

      if @order.fulfil!(actor: current_user, note: note)
        Notices.order_fulfilled(@order)
        ShopTransactionJob.perform_later(@order.id)
        redirect_to fulfilment_order_path(@order), notice: "Marked fulfilled."
      else
        redirect_to fulfilment_order_path(@order), alert: "Only a waiting order can be fulfilled."
      end
    end

    def refund
      if @order.refund!(actor: current_user)
        Notices.order_refunded(@order)
        ShopTransactionJob.perform_later(@order.id)
        redirect_to fulfilment_order_path(@order), notice: "Refunded. The coins are back."
      else
        redirect_to fulfilment_order_path(@order), alert: "Only a waiting order can be refunded."
      end
    end

    private

    # 404 rather than a redirect, for the same reason as `require_admin!`:
    # a page you cannot open is a page that is not there.
    def require_fulfiller!
      return if current_user&.can_fulfil?

      raise ActionController::RoutingError, "Not Found"
    end

    def set_order
      @order = ShopOrder.includes(:user, shop_item: :shop_item_sources).find(params[:id])
    end
  end
end
