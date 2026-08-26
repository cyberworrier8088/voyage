# frozen_string_literal: true

module Fulfilment
  # The fulfilment dashboard: the whole order book, and one page per order
  # carrying everything the person at the post desk needs — the buyer, their
  # address and phone, the options as chosen, and where to buy the item in
  # that region.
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
      @orders = paginate(orders)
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
      if @order.fulfil!(actor: current_user)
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
