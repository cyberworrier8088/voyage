# frozen_string_literal: true

require "test_helper"

class AdminShopItemsTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as create_user(admin: true)

    @lantern = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun,
                                description: "A small light.")
    @lantern.shop_item_regions.create!(region: :usa, hours: 4)
    @lantern.shop_item_regions.create!(region: :south_asia, hours: 4)

    @needle = ShopItem.create!(name: "Contraband Needle", tier: :flagship, kind: :hardware,
                               featured: true, gem_cost: 1, stock: 0)
    @needle.shop_item_regions.create!(region: :usa, hours: 100)
    @needle.shop_item_regions.create!(region: :south_asia, hours: 0,
                                      unavailable_reason: "BANNED — test")
  end

  def names = css_select("tbody tr td:first-child a").map { |cell| cell.text.strip }

  test "sells in leaves out the region a prize is banned in" do
    get admin_shop_items_path(region: "south_asia")

    assert_equal [ "Pocket Lantern" ], names
  end

  test "a sort nobody offers falls back to category order rather than raising" do
    get admin_shop_items_path(sort: "'; drop table shop_items; --")

    assert_response :success
    assert_equal [ "Contraband Needle", "Pocket Lantern" ], names
  end
end
