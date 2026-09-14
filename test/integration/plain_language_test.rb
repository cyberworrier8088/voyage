# frozen_string_literal: true

require "test_helper"

class PlainLanguageTest < ActionDispatch::IntegrationTest
  LANDING = {
    "project" => "We call each one a project",
    "shipping" => "We call that shipping it",
    "reviewer" => "A reviewer, a real person, checks it",
    "coins" => "Approval pays you in coins",
    "prizes" => "Spend coins on prizes"
  }.freeze

  test "the signed-out landing page explains project, shipping, review, coins and prizes as they appear" do
    get root_path

    assert_response :success
    LANDING.each { |term, explanation| assert_explained term, explanation }
  end

  test "onboarding explains Hackatime and the reviewer before it relies on them" do
    newcomer = create_user(name: "Bramwyn", email: "newcomer@example.com", username: "bramwyn",
                           onboarding_step: :first_project, tour_seen_at: nil)
    sign_in_as(newcomer)
    get onboarding_path(step: "first_project")

    assert_response :success
    assert_explained "Hackatime", "Hackatime is a free tool"
    assert_explained "reviewer", "A reviewer, a real person"
  end

  test "the tour explains shipping where it points at the ship button" do
    assert_includes Ui::TourComponent::SHIP_STEP[:body], "ship your project. A reviewer, a real person"
  end

  test "a gem-priced item says what gems are" do
    maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    sign_in_as(maker)
    item = ShopItem.create!(name: "Foil patch", tier: :micro, kind: :fun, stock: 5, gem_cost: 1)
    item.shop_item_regions.create!(region: :usa, hours: 4)
    get shop_item_path(item, region: "usa")

    assert_response :success
    assert_explained "gem", "Gems are rare"
  end

  private

  def assert_explained(term, explanation, within: 240)
    doc = Nokogiri::HTML(response.body)
    text = (doc.at("main") || doc.at("body")).text.gsub(/\s+/, " ")
    first = text.index(/\b#{Regexp.escape(term)}/i)
    start = text.index(explanation)

    assert start, "#{explanation.inspect} is missing from the page"
    assert first && first >= start - within && first < start + explanation.length,
           "#{term.inspect} appears before it is explained (first at #{first}, explanation at #{start})"
  end
end
