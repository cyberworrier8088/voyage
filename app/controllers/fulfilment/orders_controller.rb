# frozen_string_literal: true

module Fulfilment
  class OrdersController < ApplicationController
    before_action :require_fulfiller!
    before_action :set_order, except: :index

    def index
      orders = ShopOrder.newest_first.includes(:user, :shop_item)
      orders = orders.where(status: params[:status]) if params[:status].in?(%w[placed fulfilled refunded])
      orders = orders.where(shop_item_id: params[:shop_item_id]) if params[:shop_item_id].present?
      orders = orders.where(user_id: params[:user_id]) if params[:user_id].present?

      if params[:q].present?
        orders = orders.references(:user).where(
          "shop_orders.item_name ILIKE :t OR users.email ILIKE :t OR users.name ILIKE :t OR " \
          "users.username ILIKE :t OR users.slack_id ILIKE :t",
          t: search_term(params[:q])
        )
      end

      @orders = paginate(orders)
      @shop_items = ShopItem.order(:name)
      @filtered_user = User.find_by(id: params[:user_id]) if params[:user_id].present?
    end

    def show
      @sources = @order.shop_item.shop_item_sources.select { |s| s.region == @order.region }
      @region_row = @order.shop_item.region_row(@order.region)
      @next_order = ShopOrder.placed.where.not(id: @order.id).order(:created_at, :id).first unless @order.placed?
    end

    # admin_note is internal; the buyer never sees it.
    def update
      if @order.note!(params.expect(shop_order: [ :admin_note ])[:admin_note], actor: current_user)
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
        Notification.record!(
          user: @order.user, kind: :delivery, subject: @order,
          title: "Your #{@order.item_name} was marked as fulfilled!",
          body: @order.external_note.presence,
          path: shop_order_path(@order)
        )
        ShopTransactionJob.perform_later(@order.id)
        redirect_to fulfilment_order_path(@order), notice: "Marked fulfilled."
      else
        redirect_to fulfilment_order_path(@order), alert: "Only a pending order can be fulfilled."
      end
    end

    def refund
      if @order.refund!(actor: current_user)
        Notices.order_refunded(@order)
        ShopTransactionJob.perform_later(@order.id)
        redirect_to fulfilment_order_path(@order), notice: "Refunded. Coins have been restored to the user's balance."
      else
        redirect_to fulfilment_order_path(@order), alert: "Only a pending order can be refunded!"
      end
    end

    private

    # 404, not a redirect: a page you can't open is a page that isn't there.
    def require_fulfiller!
      return if current_user&.can_fulfil?

      raise ActionController::RoutingError, "Not Found"
    end

    def set_order
      @order = ShopOrder.includes(:user, shop_item: :shop_item_sources).find(params[:id])
    end
  end
end
