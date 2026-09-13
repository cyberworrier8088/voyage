# frozen_string_literal: true

require "test_helper"

# Category rendering per region: shows available items, hides banned ones.
class ShopCategoryTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer")
    sign_in_as(@user)

    @everywhere = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @everywhere.shop_item_regions.create!(region: :usa, hours: 4)
    @everywhere.shop_item_regions.create!(region: :india, hours: 4)

    @banned_in_india = ShopItem.create!(name: "Contraband Needle", tier: :micro, kind: :fun)
    @banned_in_india.shop_item_regions.create!(region: :usa, hours: 6)
    @banned_in_india.shop_item_regions.create!(region: :india, hours: 0,
                                               unavailable_reason: "BANNED — test")
  end

  test "a region that can buy it gets a card" do
    get shop_path(region: "usa")

    assert_select "a[href=?]", shop_item_path(@banned_in_india, region: "usa")
    assert_select "#category-panel-fun li", 2
  end

  test "a region that cannot buy it gets no card and no gap" do
    get shop_path(region: "india")

    assert_select "a[href=?]", shop_item_path(@banned_in_india, region: "india"), count: 0
    assert_select "#category-panel-fun li", 1
    assert_select ".shop-category li:empty", count: 0
  end

  test "a category with nothing on it in this region is not drawn" do
    @everywhere.shop_item_regions.find_by(region: :india)
               .update!(hours: 0, unavailable_reason: "BANNED — test")

    get shop_path(region: "india")

    assert_select "#category-panel-fun", count: 0
    assert_select "#category-tab-fun", count: 0
    # Nothing left to lead, so the All category goes with it rather than standing
    # as a heading over an empty grid.
    assert_select "#category-panel-all", count: 0
  end

  # --- The All category ---------------------------------------------------------

  test "All is one category of everything, cheapest first" do
    @everywhere.shop_item_regions.find_by(region: :usa).update!(hours: 20)   # 130 coins
    @banned_in_india.shop_item_regions.find_by(region: :usa).update!(hours: 2) # 13 coins

    get shop_path(region: "usa")

    assert_select "#category-tab-all[aria-controls=?]", "category-panel-all"
    names = css_select("#category-panel-all li .shop-card__name").map { |p| p.text.strip }

    assert_equal [ "Contraband Needle", "Pocket Lantern" ], names
  end

  test "the other categories start closed behind All" do
    get shop_path(region: "usa")

    assert_select "#category-panel-all:not([hidden])"
    assert_select "#category-panel-fun[hidden]"
  end

  # --- Featured --------------------------------------------------------------

  test "a featured item leads its category and leads All" do
    @everywhere.shop_item_regions.find_by(region: :usa).update!(hours: 40)  # dearest
    @everywhere.update!(featured: true)

    get shop_path(region: "usa")

    assert_equal "Pocket Lantern", first_card_name("#category-panel-all")
    assert_equal "Pocket Lantern", first_card_name("#category-panel-fun")
  end

  test "a featured card is marked" do
    @everywhere.update!(featured: true)

    get shop_path(region: "usa")

    assert_select "#category-panel-all li:first-child .shop-card--featured"
    assert_select ".shop-card__flag--pick", text: "Featured"
  end

  test "a sale takes the flag from a featured item but not its place" do
    @everywhere.update!(featured: true)
    @everywhere.shop_sales.create!(coins: 5, label: "Flash",
                                   starts_at: 1.hour.ago, ends_at: 1.hour.from_now)

    get shop_path(region: "usa")

    assert_select ".shop-card__flag--pick", count: 0
    assert_select "#category-panel-all li:first-child .shop-card--featured"
  end

  test "an item is not featured unless somebody says so" do
    assert_not_predicate @everywhere, :featured?

    get shop_path(region: "usa")

    assert_select ".shop-card--featured", count: 0
  end

  test "the card quotes the region's own price" do
    @everywhere.shop_item_regions.find_by(region: :usa).update!(hours: 11)

    get shop_path(region: "usa")

    assert_select ".shop-card", text: /71 coins/
  end

  test "the book is a frame the region form targets" do
    get shop_path(region: "usa")

    assert_select "turbo-frame#shop_book .shop-book"
    assert_select "form[data-turbo-frame=?]", "shop_book"
    assert_select "turbo-frame#shop_book .shop-stage", count: 0
  end

  test "a card leaves the frame rather than loading into it" do
    get shop_path(region: "usa")

    assert_select "a[href=?][data-turbo-frame=?]",
                  shop_item_path(@everywhere, region: "usa"), "_top"
    assert_select ".shop-card:not([data-turbo-frame])", count: 0
  end

  def first_card_name(panel)
    css_select("#{panel} li:first-child .shop-card__name").first.text.strip
  end

  test "an item is unlimited until a number is put on it" do
    assert_predicate @everywhere, :unlimited_stock?
    assert @everywhere.in_stock?(1_000)
  end

  test "a gemmed item leads its category" do
    @everywhere.update!(gem_cost: 1)
    @everywhere.shop_item_regions.find_by(region: :usa).update!(hours: 40)

    get shop_path(region: "usa")

    assert_equal "Pocket Lantern", first_card_name("#category-panel-fun")
  end

  test "a featured item still leads a gemmed one" do
    @everywhere.update!(gem_cost: 1)
    @banned_in_india.update!(featured: true)

    get shop_path(region: "usa")

    assert_equal "Contraband Needle", first_card_name("#category-panel-fun")
  end

  test "gems do not jump the queue on All, which stays cheapest first" do
    @everywhere.update!(gem_cost: 1)
    @everywhere.shop_item_regions.find_by(region: :usa).update!(hours: 40)

    get shop_path(region: "usa")

    assert_equal "Contraband Needle", first_card_name("#category-panel-all")
  end

  test "an item that asks for gems is marked on the category" do
    @everywhere.update!(gem_cost: 1)

    get shop_path(region: "usa")

    assert_select "#category-panel-fun .shop-card--gemmed", 1
    assert_select "#category-panel-fun .shop-card--gemmed[data-controller~=?]", "holo"
    assert_select "#category-panel-fun .shop-card--gemmed .shop-gem-price", text: /1 gem/
    # The coins are still there. The two layers are decoration and are hidden
    # from anything reading the page aloud.
    assert_select "#category-panel-fun .shop-card--gemmed", text: /26 coins/
    assert_select "#category-panel-fun .shop-card__sheen[aria-hidden=?]", "true", 1
  end

  test "an ordinary item is drawn plainly" do
    get shop_path(region: "usa")

    assert_select ".shop-card--gemmed", count: 0
    assert_select ".shop-gem-price", count: 0
  end
end
