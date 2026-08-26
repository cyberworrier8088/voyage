# frozen_string_literal: true

require "test_helper"

# Uses real spreadsheet.
class ShopCatalogueImportTest < ActiveSupport::TestCase
  def import = ShopCatalogueImport.run!(io: StringIO.new)

  test "it builds the catalogue the spreadsheet describes" do
    result = import

    assert_equal 49, result.created
    assert_equal 49, ShopItem.count
    assert_equal 49 * 9, ShopItemRegion.count
  end

  test "a priced cell becomes hours, and coins are worked out from them" do
    import
    item = ShopItem.find_by!(name: "Custom die-cut sticker pack (50)")

    assert_equal 11, item.region_row("usa").hours # "11 hrs  ($64.20)  [1]"
    assert_equal 71, item.price_in("usa")         # 11 x 6.5, rounded down
    assert_equal "micro", item.tier
    assert_equal "fun", item.kind
    assert_equal "50x 3in die-cut, one design (vendor MOQ)", item.description
  end

  test "a region with no price carries its verdict and cannot be bought" do
    import
    flipper = ShopItem.find_by!(name: "Flipper Zero")
    row = flipper.region_row("india")

    assert_not row.available?
    assert_equal "BANNED — no WPC approval", row.unavailable_reason
    assert_nil flipper.price_in("india")
    assert_equal %w[usa canada europe uk oceania], flipper.available_regions
  end

  test "sources are kept per region for whoever has to post the prize" do
    import
    flipper = ShopItem.find_by!(name: "Flipper Zero")
    usa = flipper.shop_item_sources.select { |source| source.region == "usa" }

    assert_predicate usa, :any?
    assert(usa.all? { |source| source.vendor.present? && source.url.start_with?("http") })
  end

  test "a second run updates rather than duplicating" do
    import
    second = import

    assert_equal 0, second.created
    assert_equal 49, second.updated
    assert_equal 49, ShopItem.count
    assert_equal 49 * 9, ShopItemRegion.count
  end

  test "a stale region row from a previous run does not survive" do
    import
    item = ShopItem.find_by!(name: "Flipper Zero")
    item.shop_item_regions.create!(region: :india, hours: 1) if item.region_row("india").nil?
    item.region_row("india").update!(unavailable_reason: nil, hours: 3)

    import

    assert_not item.reload.region_row("india").available?
  end

  test "every item gets a placeholder picture on this site" do
    import
    item = ShopItem.find_by!(name: "Flipper Zero")

    assert_equal "/shop/placeholders/flipper-zero.svg", item.image_url
    assert_predicate Rails.root.join("public/shop/placeholders/flipper-zero.svg"), :exist?
    assert_predicate item, :pictured?
    assert_equal item.image_url, item.picture
  end
end
