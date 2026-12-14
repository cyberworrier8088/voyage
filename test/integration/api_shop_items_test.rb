# frozen_string_literal: true

require "test_helper"

class ApiShopItemsTest < ActionDispatch::IntegrationTest
  setup do
    Setting.current.update!(launch_stage: "live")
    @user = create_user
    @key = @user.regenerate_api_key!

    @lantern = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, description: "A small light.",
                                fulfilment_instructions: "Order from the internal supplier.")
    @lantern.shop_item_regions.create!(region: :usa, hours: 4)
    @lantern.shop_item_regions.create!(region: :uk, hours: 0, unavailable_reason: "Supplier doesn't ship there.")
    size = @lantern.shop_item_options.create!(name: "Size")
    size.shop_option_values.create!(label: "Small")
    size.shop_option_values.create!(label: "Large", available: false)

    @needle = ShopItem.create!(name: "Needle", tier: :flagship, kind: :hardware, gem_cost: 1, stock: 0)
    @needle.shop_item_regions.create!(region: :uk, hours: 100)

    @hidden = ShopItem.create!(name: "Unreleased", status: :hidden)
    @campaign_only = ShopItem.create!(name: "Campaign Patch", status: :campaign_only)
    @removed = ShopItem.create!(name: "Removed", deleted_at: Time.current)
    @tutorial = ShopItem.create!(name: "Tutorial Stickers", tutorial_reward: true)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    [ @hidden, @campaign_only, @removed, @tutorial ].each { it.shop_item_regions.create!(region: :usa, hours: 1) }
  end

  def auth(key = @key) = { "Authorization" => "Bearer #{key}" }

  def items = response.parsed_body.fetch("shop_items")

  test "a request without a known key is refused" do
    get "/api/v1/shop_items"
    assert_response :unauthorized

    get "/api/v1/shop_items", headers: auth("voy_#{'x' * 32}")
    assert_response :unauthorized

    get "/api/v1/shop_items", params: { key: @key }
    assert_response :unauthorized
    assert response.parsed_body["error"].present?
  end

  test "the list holds only what the signed-out shop page shows" do
    get "/api/v1/shop_items", headers: auth

    assert_response :success
    assert_equal [ "Pocket Lantern", "Needle" ], items.pluck("name")
    refute_includes response.body, "internal supplier"
    refute_includes response.body, "Supplier doesn't ship"

    lantern = items.first
    assert_equal "fun", lantern["kind"]
    assert_equal "micro", lantern["tier"]
    assert lantern["in_stock"]
    assert_match %r{\Ahttp://www\.example\.com/}, lantern["image_url"]
    assert_equal "http://www.example.com/shop/items/#{@lantern.id}", lantern["url"]
    assert_equal [ { "name" => "Size", "values" => [ { "label" => "Small", "available" => true },
                                                     { "label" => "Large", "available" => false } ] } ],
                 lantern["options"]

    usa = lantern["regions"].find { it["region"] == "usa" }
    assert_equal({ "region" => "usa", "available" => true, "coins" => 26, "hours_min" => @lantern.hour_range("usa").min,
                   "hours_max" => @lantern.hour_range("usa").max }, usa)
    uk = lantern["regions"].find { it["region"] == "uk" }
    assert_equal({ "region" => "uk", "available" => false, "coins" => nil, "hours_min" => nil, "hours_max" => nil }, uk)

    refute items.last["in_stock"]
    assert_equal 1, items.last["gem_cost"]

    File.write(Rails.root.join("tmp/screenshots/api_shop_items.json"), JSON.pretty_generate(response.parsed_body))
  end

  test "a live sale replaces the region price" do
    @lantern.shop_sales.create!(coins: 10, label: "Launch week", starts_at: 1.hour.ago, ends_at: 1.hour.from_now)

    get "/api/v1/shop_items/#{@lantern.id}", headers: auth

    item = response.parsed_body.fetch("shop_item")
    assert_equal 10, item["regions"].find { it["region"] == "usa" }["coins"]
    assert_equal 10, item["sale"]["coins"]
    assert_equal "Launch week", item["sale"]["label"]
  end

  test "an uploaded picture is given as a full URL" do
    @lantern.image.attach(io: file_fixture("screenshot.png").open, filename: "lantern.png", content_type: "image/png")

    get "/api/v1/shop_items/#{@lantern.id}", headers: auth

    assert_match %r{\Ahttps?://[^/]+/.+}, response.parsed_body.dig("shop_item", "image_url")
  end

  test "region narrows the list to items sold there" do
    get "/api/v1/shop_items", params: { region: "uk" }, headers: auth
    assert_equal [ "Needle" ], items.pluck("name")

    get "/api/v1/shop_items", params: { region: "moon" }, headers: auth
    assert_response :bad_request
  end

  test "an item the shop doesn't list is not found" do
    [ @hidden, @campaign_only, @removed, @tutorial ].each do |item|
      get "/api/v1/shop_items/#{item.id}", headers: auth
      assert_response :not_found
    end

    get "/api/v1/shop_items/#{@lantern.id}", headers: auth
    assert_response :success
  end

  test "every key gets the same prices" do
    get "/api/v1/shop_items", headers: auth
    first = response.body

    get "/api/v1/shop_items", headers: auth(create_user(country: "GB").regenerate_api_key!)
    assert_equal first, response.body
  end

  test "a suspended account's key is refused" do
    @user.update!(suspended_at: Time.current)

    get "/api/v1/shop_items", headers: auth
    assert_response :forbidden
  end

  test "the API is closed before launch" do
    Setting.current.update!(launch_stage: "rsvp")

    get "/api/v1/shop_items", headers: auth
    assert_response :forbidden
  end

  test "a key is limited to 60 requests a minute" do
    60.times { get "/api/v1/shop_items/#{@lantern.id}", headers: auth }
    assert_response :success

    get "/api/v1/shop_items/#{@lantern.id}", headers: auth
    assert_response :too_many_requests
  end

  test "settings creates a key that is shown once, then regenerates and revokes it" do
    member = sign_in_as(create_user)
    get settings_path
    assert_select "[data-testid=api-key-value]", count: 0

    post api_key_path
    follow_redirect!
    first = css_select("[data-testid=api-key-value]").first["value"]
    assert_match(/\Avoy_\w{32}\z/, first)
    File.write(Rails.root.join("tmp/screenshots/api_key_settings.html"), response.body)
    refute_equal first, member.reload.api_key_digest
    get "/api/v1/shop_items", headers: auth(first)
    assert_response :success

    get settings_path
    assert_select "[data-testid=api-key-value]", count: 0

    post api_key_path
    follow_redirect!
    second = css_select("[data-testid=api-key-value]").first["value"]
    get "/api/v1/shop_items", headers: auth(first)
    assert_response :unauthorized
    get "/api/v1/shop_items", headers: auth(second)
    assert_response :success

    delete api_key_path
    get "/api/v1/shop_items", headers: auth(second)
    assert_response :unauthorized
    assert_nil member.reload.api_key_digest
  end
end
