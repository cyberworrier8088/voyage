# frozen_string_literal: true

require "test_helper"

class AddressRefreshTest < ActionDispatch::IntegrationTest
  ADDRESS = { "street_address" => "1 Crossroads Way", "locality" => "Dirtmouth", "region" => "CA",
              "postal_code" => "90001", "country" => "US" }.freeze

  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
    stub_hca_me
    ActionController::Base.allow_forgery_protection = true
  end

  teardown { ActionController::Base.allow_forgery_protection = false }

  test "the address is fetched again and the member returns to the page they started on" do
    buyer = sign_in_as create_veteran(name: "Cornifer")
    started_on = shop_item_path(@item, region: "usa")
    get started_on
    assert_select "form#address-refresh[action=?][method=post]", "/auth/hack_club?address_refresh=1"
    assert_select "button[form=address-refresh][name=origin][value=?]", started_on
    assert_no_match(/sign out and back/i, response.body)
    session_before = session.id.to_s

    refresh(buyer, origin: started_on, address: ADDRESS)

    assert_redirected_to started_on
    assert_equal session_before, session.id.to_s
    follow_redirect!
    assert_equal "1 Crossroads Way", buyer.reload.address_line_1
    assert_select ".plate--sunken", text: /1 Crossroads Way/
    assert_no_match(/Welcome back/, response.body)
    save_body "updated"
  end

  test "a refresh that finds no address says so" do
    buyer = sign_in_as create_veteran(name: "Cornifer")
    started_on = shop_item_path(@item, region: "usa")

    refresh(buyer, origin: started_on)

    assert_redirected_to started_on
    follow_redirect!
    assert_not buyer.reload.address_on_file?
    assert_match(/no shipping address/i, flash[:alert])
    save_body "still-missing"
  end

  test "a destination outside Voyage is ignored" do
    buyer = sign_in_as create_veteran(name: "Cornifer")

    [ "https://example.com/phish", "//example.com/phish", "/\\example.com", "shop" ].each do |origin|
      refresh(buyer, origin: origin, address: ADDRESS)
      assert_redirected_to overview_path, "#{origin.inspect} was followed"
    end
  end

  test "an ordinary sign-in still goes to the home page, whatever page it started from" do
    buyer = create_veteran(name: "Cornifer")
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: buyer.hca_id, email: buyer.email, name: buyer.name)
    post "/auth/hack_club", params: { authenticity_token: csrf_token, origin: shop_path },
                            headers: { "Referer" => shop_url }
    follow_redirect!

    assert_redirected_to overview_path
    assert_match(/Welcome back/, flash[:notice])
  end

  test "claiming a campaign reward with no address points to the refresh button" do
    buyer = sign_in_as create_veteran(name: "Cornifer")
    campaign = create_published_campaign
    enrollment = campaign.enrollments.create!(user: buyer, started_at: Time.current)

    get map_region_path(campaign.region_id)
    token = css_select("meta[name=csrf-token]").first["content"]
    post claim_reward_campaign_enrollment_path(enrollment), params: { authenticity_token: token }

    assert_redirected_to map_region_path(campaign.region_id)
    assert_match(/no shipping address/i, flash[:alert])
    assert_no_match(/sign out/i, flash[:alert])
  end

  private

  def refresh(user, origin:, address: nil)
    claims = address ? { address: address } : {}
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: user.hca_id, email: user.email, name: user.name, **claims)
    post "/auth/hack_club?address_refresh=1", params: { authenticity_token: csrf_token, origin: origin }
    follow_redirect!
  end

  def csrf_token
    get root_path
    follow_redirect! while response.redirect?
    form_token = css_select("form#address-refresh input[name=authenticity_token]").first
    (form_token || css_select("meta[name=csrf-token]").first)[form_token ? "value" : "content"]
  end

  def save_body(name)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots/address-refresh"))
    File.write(Rails.root.join("tmp/screenshots/address-refresh/#{name}.html"), response.body)
  end
end
