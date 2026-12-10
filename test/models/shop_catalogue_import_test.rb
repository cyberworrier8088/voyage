# frozen_string_literal: true

require "test_helper"

class ShopCatalogueImportTest < ActiveSupport::TestCase
  def import = ShopCatalogueImport.run!(io: StringIO.new)

  test "a priced cell becomes hours, and coins are worked out from them" do
    import
    item = ShopItem.find_by!(name: "Custom die-cut sticker pack (50)")

    assert_equal 11, item.region_row("usa").hours
    assert_equal 71, item.price_in("usa")
    assert_equal "micro", item.tier
    assert_equal "fun", item.kind
    assert_equal "50x 3in die-cut, one design (vendor MOQ)", item.description
  end

  test "a region with no price carries its verdict and cannot be bought" do
    import
    flipper = ShopItem.find_by!(name: "Flipper Zero")
    row = flipper.region_row("south_asia")

    assert_not row.available?
    assert_equal "BANNED — no WPC approval", row.unavailable_reason
    assert_nil flipper.price_in("south_asia")
    assert_equal %w[usa canada europe uk oceania], flipper.available_regions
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
    item.shop_item_regions.create!(region: :south_asia, hours: 1) if item.region_row("south_asia").nil?
    item.region_row("south_asia").update!(unavailable_reason: nil, hours: 3)

    import

    assert_not item.reload.region_row("south_asia").available?
  end
end
