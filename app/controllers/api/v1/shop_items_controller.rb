# frozen_string_literal: true

module Api
  module V1
    # Serves what a signed-out visitor sees on /shop. Prices never depend on whose key is asking.
    class ShopItemsController < BaseController
      def index
        region = params[:region].presence
        if region && ShopItemRegion.regions.exclude?(region)
          return render_error(:bad_request, "That region isn't recognized. Use one of: #{ShopItemRegion.regions.keys.join(', ')}.")
        end

        items = shop_items.to_a
        items.select! { |item| item.region_row(region)&.available? } if region
        render json: { shop_items: items.map { |item| item_json(item) } }
      end

      def show
        render json: { shop_item: item_json(shop_items.find(params[:id])) }
      end

      private

      def shop_items
        ShopItem.listed.purchasable.with_region_data.includes(shop_item_options: :shop_option_values).order(:id)
      end

      def item_json(item)
        sale = item.active_sale
        {
          id: item.id,
          name: item.name,
          description: item.description,
          kind: item.kind,
          tier: item.tier,
          featured: item.featured?,
          available: item.active?,
          in_stock: item.in_stock?,
          gem_cost: item.gem_cost,
          image_url: image_url(item),
          url: shop_item_url(item),
          sale: sale && { coins: sale.coins, label: sale.label, starts_at: sale.starts_at, ends_at: sale.ends_at },
          regions: item.shop_item_regions.sort_by { |row| ShopItemRegion.regions.fetch(row.region) }
                       .map { |row| region_json(item, row) },
          options: item.shop_item_options.map do |option|
            { name: option.name,
              values: option.shop_option_values.map { |value| { label: value.label, available: value.available? } } }
          end
        }
      end

      def region_json(item, row)
        hours = item.hour_range(row.region)
        { region: row.region, available: row.available?, coins: item.price_in(row.region),
          hours_min: hours&.min, hours_max: hours&.max }
      end

      def image_url(item)
        picture = item.picture
        picture.is_a?(String) ? URI.join(request.base_url, picture).to_s : url_for(picture)
      end
    end
  end
end
