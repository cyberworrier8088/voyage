# frozen_string_literal: true

require "application_system_test_case"

class AdminPagesRenderTest < ApplicationSystemTestCase
  setup do
    @admin = create_user(name: "Elderbug", admin: true)
    @maker = create_user(name: "Quirrel", onboarded_at: 1.hour.from_now)
    create_user(name: "Cloth", referrer: @maker, onboarding_skipped_at: Time.current)
    @project = create_shipped_project(user: @maker, title: "Lantern Router")
    @item = ShopItem.create!(name: "Sticker sheet", kind: :fun, description: "Ten stickers.")
    ShopItemRegion::LABELS.each_key { |region| @item.shop_item_regions.create!(region: region, hours: 2) }
    @doc = Doc.create!(title: "House rules", heading: "Start", body: "Be kind.", published: true)
    @campaign = create_published_campaign
    sign_in_as @admin
  end

  test "admin and settings pages render at desktop and phone widths" do
    pages = {
      "dashboard" => admin_root_path,
      "users" => admin_users_path,
      "user" => admin_user_path(@maker),
      "user_edit" => edit_admin_user_path(@maker),
      "audit_log" => admin_audit_log_path,
      "projects" => admin_projects_path,
      "project" => admin_project_path(@project),
      "project_edit" => edit_admin_project_path(@project),
      "items" => admin_shop_items_path,
      "item" => admin_shop_item_path(@item),
      "item_edit" => edit_admin_shop_item_path(@item),
      "campaigns" => admin_campaigns_path,
      "campaign_edit" => edit_admin_campaign_path(@campaign),
      "docs" => admin_docs_path,
      "doc_edit" => edit_admin_doc_path(@doc),
      "announcements" => admin_announcements_path,
      "announcement_new" => new_admin_announcement_path,
      "config" => admin_config_path,
      "stats" => admin_stats_path,
      "stats_funnel" => admin_stats_path(tab: "funnel"),
      "settings" => settings_path,
      "profile_settings" => profile_settings_path
    }

    [ [ "desktop", 1400, 1100 ], [ "phone", 375, 800 ] ].each do |label, width, height|
      page.current_window.resize_to(width, height)
      pages.each do |name, path|
        visit path
        assert_no_text "We're sorry, but something went wrong"
        full_page_screenshot "admin_pages/#{label}/#{name}"
      end
    end
  end

  private

  def full_page_screenshot(name)
    settle_the_screen
    path = Rails.root.join("tmp/screenshots/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.driver.browser.save_full_page_screenshot(path.to_s)
  end
end
