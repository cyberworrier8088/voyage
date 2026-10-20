# frozen_string_literal: true

# Serialises live shop items, with their regions, sources, options and picture URL, to the JSON that
# ShopImport reads back. Prices are exported as hours, the unit the catalogue is priced in.
class ShopExport
  FORMAT = "voyage-shop/1"

  SCALAR = %w[name tier kind status description featured tutorial_reward gem_cost stock
              fulfilment_instructions image_url].freeze

  def initialize(items, url_options: {})
    @items = items
    @url_options = url_options
  end

  def to_h
    { "format" => FORMAT, "exported_at" => Time.current.iso8601, "items" => @items.map { |item| row(item) } }
  end

  def to_json(*) = JSON.pretty_generate(to_h)

  def filename = "voyage-shop-#{Time.current.strftime('%Y-%m-%d')}.json"

  private

  def row(item)
    item.attributes.slice(*SCALAR).merge(
      "image" => image_url(item),
      "regions" => item.shop_item_regions.sort_by(&:region).map { |r| r.attributes.slice("region", "hours", "unavailable_reason") },
      "sources" => item.shop_item_sources.sort_by { |s| [ s.region, s.vendor ] }.map { |s| s.attributes.slice("region", "vendor", "url") },
      "options" => item.shop_item_options.map do |option|
        { "name" => option.name, "position" => option.position,
          "values" => option.shop_option_values.map { |v| v.attributes.slice("label", "available", "position") } }
      end
    )
  end

  def image_url(item)
    return nil unless item.image.attachment&.persisted?
    return item.image.url if item.image.blob.service.public?

    Rails.application.routes.url_helpers.rails_blob_url(item.image, **@url_options)
  end
end
