# frozen_string_literal: true

require "application_system_test_case"

# Ways it could fail: hovering a marked link fetches nothing, the click fetches the page a second time,
# or an unmarked link such as the map starts prefetching too.
class LinkPrefetchSystemTest < ApplicationSystemTestCase
  test "hovering a marked link fetches its page once, and the map link stays unfetched" do
    item = ShopItem.create!(name: "Soldering iron", kind: :grant, tier: :grant, featured: true)
    item.shop_item_regions.create!(region: :usa, hours: 12)
    sign_in_as(create_user(shop_region: "usa"))

    visit shop_path(region: "usa")
    find(".dock a", text: "Map").hover
    find(".dock a", text: "Feed").hover
    assert eventually { fetched("/feed") == 1 }, "the hovered dock link was not prefetched"
    find(".shop-card", text: item.name).hover
    assert eventually { fetched("/shop/items/#{item.id}") == 1 }, "the hovered card was not prefetched"
    assert_equal 0, fetched("/home")

    find(".shop-card", text: item.name).click
    assert_selector "h1", text: item.name
    assert_equal 1, fetched("/shop/items/#{item.id}")
    screenshot("shop_prefetch_item")
  end

  private

  FETCHED_JS = "performance.getEntriesByType('resource').map((e) => new URL(e.name).pathname)"

  def fetched(path)
    evaluate_script(FETCHED_JS).count(path)
  end
end
