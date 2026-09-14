# frozen_string_literal: true

require "application_system_test_case"

class ReducedMotionTest < ApplicationSystemTestCase
  driven_by :headless_firefox_still

  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")

    create_project(user: @maker, title: "Wayward Compass",
                   description: "A pocket cartographer that redraws the map as you walk it.",
                   hackatime_names: %w[wayward-compass])
  end

  test "the movement comes off and the states stay" do
    sign_in_as(@maker)
    visit projects_path

    assert page.evaluate_script("window.matchMedia('(prefers-reduced-motion: reduce)').matches"),
           "this browser was not launched preferring reduced motion"

    card = find(".plate.lift", match: :first)
    assert_equal "none", computed(card, "transitionProperty"),
                 "the kit is still transitioning"

    key = find(".key", match: :first)
    assert_equal "none", computed(key, "transitionProperty"), "keys are still transitioning"

    focus(key)
    assert_equal "none", computed(key, "transform"), "the key lift survived reduced motion"

    focus(card)
    assert_equal "none", computed(card, "transform"), "the lift survived reduced motion"
    assert ringed?(card), "reduced motion took the focus ring with it"

    screenshot "24-reduced-motion"
  end

  test "every added effect collapses to an instant state" do
    sign_in_as(@maker)

    assert_equal "none", computed(find(".toast", match: :first), "animationName"), "the toast still slides in"
    assert_equal "none", computed(find(".account__coins"), "animationName"), "the coin tally still pops"

    ShopItem.create!(name: "Sticker sheet", tier: :micro, kind: :fun, stock: 5)
      .shop_item_regions.create!(region: :usa, hours: 4)
    ShopItem.create!(name: "Soldering iron", tier: :micro, kind: :tools, stock: 5)
      .shop_item_regions.create!(region: :usa, hours: 4)
    visit shop_path
    all(".shop-book__tab")[1].click
    panel = find("[data-tabs-target=panel]:not([hidden])", match: :first)
    assert_equal "none", computed(panel, "animationName"), "the tab panel still rises"

    visit projects_path
    key = find(".key", match: :first)
    page.driver.browser.action.move_to(key.native).click_and_hold.perform
    assert_equal "none", computed(key, "transform"), "the press still squashes"
    page.driver.browser.action.release.perform
  end

  test "a pressed key still drops, with no spring after it" do
    sign_in_as(@maker)
    visit projects_path

    key = find(".key.key--secondary", match: :first)
    page.driver.browser.action.move_to(key.native).click_and_hold.perform
    assert_selector ".key.is-pressed"
    page.driver.browser.action.release.perform

    assert_no_selector ".key.is-sprung"
    assert_no_selector ".key.is-pressed"
  end

  test "a stat is the number, without the count" do
    admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                        slack_id: "U0GATEKEEPER")
    sign_in_as(admin)
    visit admin_root_path

    assert_selector ".tally", minimum: 1
    assert_selector ".tally", text: User.count.to_s
  end

  test "the ship moment does not play, and nothing is missing because of it" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(project)

    assert_selector ".outcome"
    assert_no_selector "[data-outcome-played]", visible: :all
    assert_no_selector ".outcome--staged"
    assert_no_selector ".outcome__step--waiting", visible: :all

    assert_text "Shipped."
    assert_text "coins"
    assert_selector ".outcome__step", count: 4

    screenshot "26-ship-moment-still"
  end

  private

  def focus(element)
    page.evaluate_script("arguments[0].focus({ focusVisible: true })", element)
  end

  def computed(element, property)
    page.evaluate_script("getComputedStyle(arguments[0])[arguments[1]]", element, property)
  end

  def ringed?(element)
    hex = page.evaluate_script(
      "getComputedStyle(document.documentElement).getPropertyValue('--color-blue-600').trim()"
    )
    channels = hex.delete("#").scan(/../).map { |pair| pair.to_i(16) }
    computed(element, "boxShadow").include?("rgb(#{channels.join(', ')})")
  end
end
