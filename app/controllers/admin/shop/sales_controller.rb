# frozen_string_literal: true

module Admin
  module Shop
    class SalesController < BaseController
      before_action :set_sale

      def edit
      end

      def update
        before = @sale.summary

        if @sale.update(sale_params)
          @item.record_version!(actor: current_user, diff: { "sale" => { "from" => before, "to" => @sale.summary } })
          redirect_to admin_shop_item_path(@item), notice: "Sale updated."
        else
          render :edit, status: :unprocessable_content
        end
      end

      def toggle
        before = @sale.summary
        @sale.update!(enabled: !@sale.enabled?)
        @item.record_version!(actor: current_user,
                              diff: { "sale" => { "from" => before, "to" => "#{before}, #{@sale.enabled? ? 'enabled' : 'disabled'}" } })
        redirect_to admin_shop_item_path(@item), notice: @sale.enabled? ? "Sale enabled." : "Sale disabled."
      rescue ActiveRecord::RecordInvalid => e
        redirect_to admin_shop_item_path(@item), alert: e.record.errors.full_messages.to_sentence
      end

      # A sale that already ran stays on record for the price history; only one still ahead can go.
      def destroy
        return redirect_to admin_shop_item_path(@item), alert: "A sale that has started can't be cancelled." unless @sale.upcoming?

        @sale.destroy!
        @item.record_version!(actor: current_user, diff: { "sale" => { "from" => @sale.summary, "to" => "cancelled" } })
        redirect_to admin_shop_item_path(@item), status: :see_other, notice: "Sale cancelled."
      end

      private

      def set_sale
        @item = ::ShopItem.find(params[:item_id])
        @sale = @item.shop_sales.find(params[:id])
      end

      def sale_params
        params.expect(shop_sale: [ :coins, :label, :starts_at, :ends_at, :enabled ])
      end
    end
  end
end
