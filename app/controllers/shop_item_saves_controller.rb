# frozen_string_literal: true

class ShopItemSavesController < ApplicationController
  include ShopRegionSelection

  throttle to: 30, within: 1.minute, only: :create, by: -> { current_user.id }, with: -> { throttled_form }

  before_action :set_item

  def create
    current_user.saved_shop_items.create!(shop_item: @item)
    replace_or_back
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    replace_or_back
  end

  def destroy
    current_user.saved_shop_items.where(shop_item: @item).delete_all
    replace_or_back
  end

  private

  def set_item
    @item = ShopItem.listed_for(current_user).find(params[:shop_item_id])
  end

  def replace_or_back
    region = chosen_region
    saved = current_user.saved_shop_items.exists?(shop_item: @item)

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace_all(".#{SaveItemButtonComponent.target(@item)}",
                                   SaveItemButtonComponent.new(viewer: current_user, item: @item, saved: saved, region: region)),
          turbo_stream.update("shop_saved_items", partial: "shop/saved_items", locals: {
            items: ShopItem.saved_by(current_user, region: region), region: region,
            coins_held: current_user.spendable_coins, gems_held: current_user.spendable_gems,
            saved_ids: current_user.saved_shop_items.pluck(:shop_item_id).to_set
          })
        ]
      end
      format.html { redirect_back fallback_location: shop_item_path(@item, region: region) }
    end
  end
end
