# frozen_string_literal: true

module Admin
  module Shop
    # The orders queue. Fulfilling and refunding both just stamp the order:
    # nothing is deleted, so the list stays the record of what was sold.
    class OrdersController < BaseController
      before_action :set_order, only: %i[fulfil refund update]

      def index
        orders = ::ShopOrder.newest_first.includes(:user, :shop_item)
        orders = orders.where(status: params[:status]) if params[:status].in?(%w[placed fulfilled refunded])
        @orders = paginate(orders)
      end

      # The internal note. The participant never sees this one.
      def update
        if @order.update(order_params)
          redirect_to admin_shop_orders_path, notice: "Note saved."
        else
          redirect_to admin_shop_orders_path,
                      alert: @order.errors.full_messages.to_sentence
        end
      end

      def fulfil
        if @order.fulfil!(actor: current_user)
          Notices.order_fulfilled(@order)
          ShopTransactionJob.perform_later(@order.id)
          redirect_to admin_shop_orders_path, notice: "Marked fulfilled."
        else
          redirect_to admin_shop_orders_path, alert: "Only a waiting order can be fulfilled."
        end
      end

      def refund
        if @order.refund!(actor: current_user)
          Notices.order_refunded(@order)
          ShopTransactionJob.perform_later(@order.id)
          redirect_to admin_shop_orders_path, notice: "Refunded. The coins are back."
        else
          redirect_to admin_shop_orders_path, alert: "Only a waiting order can be refunded."
        end
      end

      private

      def set_order = @order = ::ShopOrder.find(params[:id])

      def order_params = params.expect(shop_order: [ :admin_note ])
    end
  end
end
