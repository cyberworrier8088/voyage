# frozen_string_literal: true

require "test_helper"

class SignedOutBrowsingTest < ActionDispatch::IntegrationTest
  setup do
    @campaign = create_published_campaign(region_id: 1)
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :usa, hours: 4)
  end

  test "the map shows without islands, journal, balances or profile" do
    get overview_path

    assert_response :success
    assert_select "svg.overview__stage-svg"
    assert_select "a.map-region", count: 0
    assert_select "a.map-tbh, a.map-fishing", count: 0
    assert_select ".home-book", count: 0
    assert_select ".journal-open", count: 0
    assert_select ".band__chip--coins, .band__chip--gems", count: 0
    assert_select ".band__account", count: 0
    assert_select "a.band__signup[href=?]", root_path, text: /Sign up now/
    assert_select "nav.dock a[href=?]", shop_path
    assert_select "form.map-rainbow__form[action=?]", rainbow_claim_path
    assert_select "a.band__logo[href=?]", root_path
    assert_select ".voyage-promo:not(.voyage-promo--band) a[href=?]", root_path

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/signed_out_map.html"), response.body)
  end

  test "a signed-out pot of gold claim is refused with a sign-up message" do
    post rainbow_claim_path

    assert_redirected_to overview_path
    assert_equal "Sign up to collect the pot of gold.", flash[:alert]
  end

  test "the landing and onboarding pages carry no promo banner" do
    get root_path
    assert_select ".voyage-promo", count: 0

    post start_onboarding_path, params: { email: "bram@example.com" }
    get onboarding_path(step: Onboarding::FIRST_STEP)
    assert_response :success
    assert_select ".voyage-promo", count: 0
  end

  test "a region page still needs a sign-in" do
    get map_region_path(1)

    assert_redirected_to root_path
  end

  test "the shop lists items with a sign-in key instead of buy" do
    get shop_path(region: "usa")

    assert_response :success
    assert_select "a[href=?]", shop_item_path(@item, region: "usa")
    assert_select ".shop-price__buy", text: "Sign in"
    assert_select ".shop-price__buy", text: "Buy", count: 0
    assert_select ".shop-price__cost", text: /\A~\d+ hours?\z/
    assert_select ".shop-price .currency-icon", count: 0
    assert_select ".book__tools a[href=?]", inventory_path, count: 0
    assert_select ".band__chip--coins", count: 0
    assert_select ".band .voyage-promo--band a[href=?]", root_path
    assert_select "body > .voyage-promo", count: 0

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/signed_out_shop.html"), response.body)
  end

  test "an item page offers a sign-in instead of a purchase" do
    get shop_item_path(@item, region: "usa")

    assert_response :success
    assert_select "form[action=?]", auth_request_path(provider: "hack_club")
    assert_select "#shop_order_form", count: 0
    assert_select "button", text: /Purchase/, count: 0
  end

  test "the feed reads without follow buttons or the for-you tab" do
    author = create_user(username: "sprout")
    project = create_project(user: author)
    create_devlog(project)

    get feed_path

    assert_response :success
    assert_select ".feed-card", minimum: 1
    assert_select "form[action=?]", follows_path, count: 0
    assert_select "a[href=?]", for_you_feed_path, count: 0

    get for_you_feed_path
    assert_redirected_to root_path
  end
end
