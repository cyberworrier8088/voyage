# frozen_string_literal: true

require "application_system_test_case"
require_relative "../page_walk"

class InventoryAndCampaignFormTest < ApplicationSystemTestCase
  include PageWalk

  setup do
    build_world
    page.current_window.resize_to(1400, 1100)
  end

  test "inventory badges and orders tabs" do
    sign_in_as(@maker)
    visit inventory_path
    assert_selector "h1", text: "Inventory"
    snap "inventory-badges"

    assert_no_text "Complete the The"

    click_on "Orders"
    assert_selector "##{ActionView::RecordIdentifier.dom_id(@order)}"
    assert_no_selector ".inventory-book__filters"
    snap "inventory-orders"

    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit inventory_path
    snap "inventory-badges-mobile"
    click_on "Orders"
    snap "inventory-orders-mobile"
  end

  test "inventory with no orders links to the shop" do
    sign_in_as(@admin)
    visit inventory_path
    click_on "Orders"
    assert_link "Open the shop", href: shop_path
    snap "inventory-orders-empty"
  end

  test "admin campaign new and edit forms" do
    sign_in_as(@admin)
    visit new_admin_campaign_path
    assert_selector "h1", text: "New campaign"
    click_on "Add step"
    snap "campaign-new", full: true

    visit edit_admin_campaign_path(@campaign)
    assert_selector "h1", text: @campaign.title
    rows = all("[data-nested-form-row]", minimum: 2)
    assert rows.first.find("[data-nested-form-up]").disabled?
    assert rows.last.find("[data-nested-form-down]").disabled?
    assert_no_text "Unsaved changes"

    second_title = rows[1].find_field("Step title").value
    rows[1].find("[data-nested-form-up]").click
    assert_equal second_title, all("[data-nested-form-row]").first.find_field("Step title").value
    assert_text "Unsaved changes"
    assert_save_bar_flush
    snap "campaign-edit", full: true

    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit edit_admin_campaign_path(@campaign)
    snap "campaign-edit-mobile", full: true
  end

  test "project form save bar sits on the bottom edge" do
    sign_in_as(@maker)
    visit new_project_path
    assert_save_bar_flush
    snap "project-new-bottom"
  end

  private

  def assert_save_bar_flush
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    gap = page.evaluate_script(<<~JS)
      (() => {
        const bar = document.querySelector('.save-bar').getBoundingClientRect()
        const footer = document.querySelector('main + footer')
        const edge = footer ? footer.getBoundingClientRect().top : window.innerHeight
        return Math.round(edge - bar.bottom)
      })()
    JS
    assert_equal 0, gap
  end

  def snap(name, full: false)
    settle_the_screen
    if full
      height = page.evaluate_script("document.documentElement.scrollHeight")
      page.current_window.resize_to(page.current_window.size.first, height)
    end
    path = Rails.root.join("tmp/screenshots/inventory-campaign/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.save_screenshot(path)
  end
end
