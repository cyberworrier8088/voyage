# frozen_string_literal: true

require "application_system_test_case"

class DarkAdminScreensTest < ApplicationSystemTestCase
  setup do
    @admin = create_user(name: "Elderbug", username: "elderbug", admin: true)
    @reviewer = create_reviewer(name: "Myla", username: "myla")
    @maker = create_veteran(name: "Quirrel", username: "quirrel", address_line_1: "1 Crossroads Way", country: "US")

    @pending = create_project(user: @maker, title: "Lantern Router", hackatime_names: %w[lantern-router])
    create_devlog(@pending)
    @pending.ship!(actor: @maker)
    record_ship_hours(@pending.reload, seconds: 12 * 3600, ai_seconds: 3600)

    @approved = create_released_project(user: @maker, title: "Map Inks")
    @hour_review = @approved.hour_reviews.sole
    @hour_review.update!(airtable_record_id: "recExp", exported_at: Time.current)

    @item = ShopItem.create!(name: "Pocket Lantern", kind: :fun, tier: :micro, stock: 5,
                             description: "A small brass lantern.")
    ShopItemRegion::LABELS.each_key { |region| @item.shop_item_regions.create!(region: region, hours: 2) }
    @order = order_for(@maker, status: :placed)
    order_for(@maker, status: :fulfilled)
    order_for(@maker, status: :rejected)
    order_for(create_user(name: "Cloth"), status: :awaiting_verification)

    @doc = Doc.create!(title: "House rules", heading: "Start", body: "Be kind.", published: true)
    @campaign = create_published_campaign
    Announcement.create!(title: "Shop restock", body: "New lanterns are in.", created_by: @admin, published: true)
    create_circuit(@maker, create_user(name: "Hornet"))
    SlackDrop.create!(kind: :messages, channel_id: "C123", message_ts: "1700000000.000001", coins: 2,
                      claimed_at: Time.current, claimed_by: @maker)
    SlackDrop.create!(kind: :messages, channel_id: "C123", message_ts: "1700000001.000001", coins: 3)

    AdminAction.record(actor: @admin, target: @maker, action: "user.updated",
                       changes: { "name" => { "from" => "Quirel", "to" => "Quirrel" } })
    AdminAction.record(actor: @admin, target: @maker, action: "user.suspended", changes: { "reason" => "Alt account." })
    AdminAction.record(actor: @admin, target: @approved, action: "project.revert")

    sign_in_as @admin
    visit admin_root_path
    execute_script("document.cookie = 'theme=dark; path=/'")
  end

  test "admin, review and fulfilment pages in the dark theme" do
    {
      "review-queue" => review_root_path,
      "review-project" => review_project_path(@pending),
      "review-project-reject" => review_project_path(@pending, review_kind: "reject"),
      "review-checks" => review_project_checks_path(@pending),
      "unified-reviews" => review_unified_reviews_path,
      "unified-review" => review_unified_review_path(@hour_review),
      "admin-dashboard" => admin_root_path,
      "admin-users" => admin_users_path,
      "admin-user" => admin_user_path(@maker),
      "admin-user-edit" => edit_admin_user_path(@maker),
      "admin-projects" => admin_projects_path,
      "admin-project" => admin_project_path(@approved),
      "admin-project-pending" => admin_project_path(@pending),
      "admin-project-edit" => edit_admin_project_path(@approved),
      "admin-stats" => admin_stats_path,
      "admin-stats-funnel" => admin_stats_path(tab: "funnel"),
      "admin-audit-log" => admin_audit_log_path,
      "admin-campaigns" => admin_campaigns_path,
      "admin-campaign" => admin_campaign_path(@campaign),
      "admin-campaign-edit" => edit_admin_campaign_path(@campaign),
      "admin-circuits" => admin_circuits_path,
      "admin-docs" => admin_docs_path,
      "admin-doc-edit" => edit_admin_doc_path(@doc),
      "admin-doc-import" => new_admin_doc_import_path,
      "admin-announcements" => admin_announcements_path,
      "admin-announcement-new" => new_admin_announcement_path,
      "admin-slack-drops" => admin_slack_drops_path,
      "admin-config" => admin_config_path,
      "admin-rsvps" => admin_rsvps_path,
      "shop-items" => admin_shop_items_path,
      "shop-item" => admin_shop_item_path(@item),
      "shop-item-edit" => edit_admin_shop_item_path(@item),
      "shop-item-new" => new_admin_shop_item_path,
      "shop-item-versions" => versions_admin_shop_item_path(@item),
      "shop-import" => new_admin_shop_import_path,
      "fulfilment" => fulfilment_root_path,
      "fulfilment-all" => fulfilment_root_path(status: "all"),
      "fulfilment-order" => fulfilment_order_path(@order)
    }.each do |name, path|
      visit path
      assert_dark name
      full_page_shot name
    end
  end

  test "review dialogs in the dark theme" do
    visit review_project_path(@pending)
    assert_dark "review-project"

    open_pill_dialog "hours"
    shot "dialog-review-hours"
    close_dialog

    open_pill_dialog "checks"
    shot "dialog-review-checks"
    close_dialog

    open_pill_dialog "fraud"
    shot "dialog-review-fraud"
    close_dialog

    click_on "Tag a reviewer"
    assert_selector "#tag-picker-dialog[open]"
    shot "dialog-review-tag-picker"
    close_dialog

    fill_in "review_decision[approved_hours]", with: "8"
    fill_in "review_decision[hours_justification]", with: "Two evenings are one file open."
    fill_in "review_decision[justification]", with: "Commits match the rest."
    fill_in "review_decision[technical_features]", with: "A parser."
    fill_in "review_decision[message]", with: "Nice parser."
    find("[data-verdict=approve] button").click
    assert_selector "[data-review-form-target=preview]", visible: true
    shot "dialog-review-approve-preview"
  end

  test "admin disclosure forms in the dark theme" do
    visit admin_users_path(q: "Quirrel")
    find("details.mb-6 > summary").click
    assert_dark "admin-users-bulk-message"
    full_page_shot "form-admin-users-bulk-message"

    visit fulfilment_order_path(@order)
    find("details", match: :first).find("summary").click
    assert_dark "fulfilment-order-shipping"
    full_page_shot "form-fulfilment-order-shipping"

    visit review_project_path(@pending)
    find("details.review-more > summary").click
    assert_dark "review-more"
    shot "menu-review-more"
  end

  private

  def order_for(user, **attrs)
    ShopOrder.create!({ user: user, shop_item: @item, item_name: @item.name, quantity: 1, region: "usa",
                        unit_coins: 60, total_coins: 60, unit_gems: 0, total_gems: 0 }.merge(attrs))
  end

  def assert_dark(name)
    assert_no_text "We're sorry, but something went wrong"
    assert_equal "dark", evaluate_script("document.documentElement.getAttribute('data-theme')"), name
  end

  def open_pill_dialog(key)
    find(:xpath, "//dialog[@id='#{key}-dialog']/preceding-sibling::button").click
    assert_selector "##{key}-dialog[open]"
  end

  def close_dialog
    find("dialog[open]").send_keys(:escape)
    assert_no_selector "dialog[open]"
  end

  def shot(name)
    screenshot "dark-admin/#{name}"
  end

  def full_page_shot(name)
    settle_the_screen
    path = Rails.root.join("tmp/screenshots/dark-admin/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.driver.browser.save_full_page_screenshot(path.to_s)
  end
end
