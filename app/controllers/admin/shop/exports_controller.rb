# frozen_string_literal: true

module Admin
  module Shop
    class ExportsController < BaseController
      def show
        export = ShopExport.new(::ShopItem.live.with_region_data.includes(:shop_item_sources, shop_item_options: :shop_option_values)
                                           .order(:kind, :tier, :name),
                                url_options: { host: request.host, port: request.optional_port, protocol: request.protocol })
        send_data export.to_json, filename: export.filename, type: "application/json"
      end
    end
  end
end
