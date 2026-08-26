# frozen_string_literal: true

require "test_helper"

# Filters on admin shop items list. Each filter is a query param so filtered list is linkable.
class AdminShopItemsTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as create_user(admin: true)

    @lantern = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun,
                                description: "A small light.")
    @lantern.shop_item_regions.create!(region: :usa, hours: 4)
    @lantern.shop_item_regions.create!(region: :india, hours: 4)

    @needle = ShopItem.create!(name: "Contraband Needle", tier: :flagship, kind: :hardware,
                               featured: true, gem_cost: 1, stock: 0)
    @needle.shop_item_regions.create!(region: :usa, hours: 100)
    @needle.shop_item_regions.create!(region: :india, hours: 0,
                                      unavailable_reason: "BANNED — test")
  end

  def names = css_select("tbody tr td:first-child a").map { |cell| cell.text.strip }

  test "the list shows everything with no filters on" do
    get admin_shop_items_path

    assert_response :success
    assert_equal 2, names.size
  end

  test "the search box narrows by name and by description" do
    get admin_shop_items_path(q: "lantern")
    assert_equal [ "Pocket Lantern" ], names

    get admin_shop_items_path(q: "small light")
    assert_equal [ "Pocket Lantern" ], names
  end

  test "the category, the tier and the status each narrow the list" do
    get admin_shop_items_path(kind: "fun")
    assert_equal [ "Pocket Lantern" ], names

    get admin_shop_items_path(tier: "flagship")
    assert_equal [ "Contraband Needle" ], names

    @needle.update!(status: :hidden)
    get admin_shop_items_path(status: "hidden")
    assert_equal [ "Contraband Needle" ], names
  end

  test "sells in leaves out the region a prize is banned in" do
    get admin_shop_items_path(region: "india")

    assert_equal [ "Pocket Lantern" ], names
    assert_select "th", text: "Price here"
  end

  test "show picks out the featured, the gemmed and the sold out" do
    get admin_shop_items_path(show: "featured")
    assert_equal [ "Contraband Needle" ], names

    get admin_shop_items_path(show: "gemmed")
    assert_equal [ "Contraband Needle" ], names

    get admin_shop_items_path(show: "sold_out")
    assert_equal [ "Contraband Needle" ], names
  end

  test "an item priced nowhere can be found, and is quoted as such" do
    orphan = ShopItem.create!(name: "Half Imported Thing", tier: :micro)

    get admin_shop_items_path(show: "nowhere")

    assert_equal [ orphan.name ], names
    assert_select "tbody td", text: "Nowhere"
  end

  test "sorting by price runs both ways and quotes the region when one is picked" do
    get admin_shop_items_path(sort: "cheapest")
    assert_equal [ "Pocket Lantern", "Contraband Needle" ], names

    get admin_shop_items_path(sort: "dearest")
    assert_equal [ "Contraband Needle", "Pocket Lantern" ], names

    get admin_shop_items_path(region: "india", sort: "cheapest")
    assert_select "tbody td", text: /26 coins/
  end

  test "an item priced nowhere sits at the bottom whichever way the list runs" do
    ShopItem.create!(name: "Half Imported Thing", tier: :micro)

    get admin_shop_items_path(sort: "dearest")
    assert_equal "Half Imported Thing", names.last

    get admin_shop_items_path(sort: "cheapest")
    assert_equal "Half Imported Thing", names.last
  end

  test "sorting by stock puts the rationed first and unlimited last" do
    get admin_shop_items_path(sort: "stock")

    assert_equal [ "Contraband Needle", "Pocket Lantern" ], names
  end

  test "a sort nobody offers falls back to category order rather than raising" do
    get admin_shop_items_path(sort: "'; drop table shop_items; --")

    assert_response :success
    # Hardware is the first category, fun the fourth.
    assert_equal [ "Contraband Needle", "Pocket Lantern" ], names
  end

  test "a filter that matches nothing says so instead of showing an empty table" do
    get admin_shop_items_path(q: "nothing called this")

    assert_response :success
    assert_select "table", count: 0
    assert_select "p", text: /Nothing in the catalogue matches/
  end
end
