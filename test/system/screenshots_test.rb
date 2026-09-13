# frozen_string_literal: true

require "application_system_test_case"

# Renders every reachable page in headless Firefox and saves a screenshot of
# each to tmp/screenshots/pages/, as proof that the whole kit paints.
class ScreenshotsTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1),
                            program_ends_on: 6.weeks.from_now.to_date,
                            patch_notes: "Round two is open. Bring something finished.")

    @admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                         slack_id: "U0GATEKEEPER", username: "quirrel", role: :super_admin)
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER",
                            username: "cornifer", tagline: "Mapping the parts nobody walks twice.",
                            bio: "I draw maps of places that keep moving.")
    @reviewer = create_reviewer(name: "Elderbug", email: "elderbug@example.com", username: "elderbug")

    @project = create_project(user: @maker, title: "Wayward Compass",
                              description: "A pocket cartographer that redraws the map as you walk it.",
                              hackatime_names: %w[wayward-compass])
    @project.hackatime_links.first.update!(counted_seconds: 41_400, counted_at: Time.current)
    @project.ship!(actor: @maker)
    create_devlog(@project)
    @project.comment!(actor: @reviewer, internal: false, body: "Thanks for the quick turnaround.")

    @shipped = create_project(user: @maker, title: "Lumafly Lantern",
                              description: "A tiny lamp that follows your cursor.",
                              hackatime_names: %w[lantern])
    @shipped.ship!(actor: @maker)
    @shipped.approve!(reviewer: @reviewer, message: "Lovely work.", justification: "Checks out.")

    @campaign = create_published_campaign
    @item = ShopItem.create!(name: "Sticker sheet", tier: :micro, kind: :fun, stock: 5)
    @item.shop_item_regions.create!(region: :usa, hours: 4)
    @order = ShopOrder.create!(user: @maker, shop_item: @item, item_name: @item.name,
                               quantity: 1, status: :placed, region: "usa",
                               unit_coins: 26, total_coins: 26, unit_gems: 0, total_gems: 0)
  rescue StandardError => e
    raise "screenshot fixtures could not be built: #{e.class}: #{e.message}"
  end

  PUBLIC = {
    "gate" => -> { root_path },
    "profile-public" => -> { profile_path("cornifer") },
    "project-public" => -> { public_project_path("cornifer", @shipped) }
  }.freeze

  PARTICIPANT = {
    "home" => -> { overview_path },
    "projects" => -> { projects_path },
    "project-new" => -> { new_project_path },
    "project-show" => -> { project_path(@project) },
    "project-edit" => -> { edit_project_path(@project) },
    "shop" => -> { shop_path },
    "shop-item" => -> { shop_item_path(@item, region: "usa") },
    "inventory" => -> { inventory_path },
    "leaderboard" => -> { leaderboard_path },
    "map-region" => -> { map_region_path(@campaign.region_id) },
    "profile-settings" => -> { profile_settings_path },
    "profile-own" => -> { profile_path("cornifer") }
  }.freeze

  STAFF = {
    "review-queue" => -> { review_root_path },
    "review-project" => -> { review_project_path(@project) },
    "unified-reviews" => -> { review_unified_reviews_path },
    "fulfilment" => -> { fulfilment_root_path },
    "fulfilment-order" => -> { fulfilment_order_path(@order) },
    "admin-overview" => -> { admin_root_path },
    "admin-users" => -> { admin_users_path },
    "admin-user" => -> { admin_user_path(@maker) },
    "admin-user-edit" => -> { edit_admin_user_path(@maker) },
    "admin-projects" => -> { admin_projects_path },
    "admin-project" => -> { admin_project_path(@project) },
    "admin-project-edit" => -> { edit_admin_project_path(@project) },
    "admin-config" => -> { admin_config_path },
    "admin-errors" => -> { admin_error_reports_path },
    "admin-campaigns" => -> { admin_campaigns_path },
    "admin-campaign" => -> { admin_campaign_path(@campaign) },
    "admin-campaign-edit" => -> { edit_admin_campaign_path(@campaign) },
    "admin-shop-items" => -> { admin_shop_items_path },
    "admin-shop-item" => -> { admin_shop_item_path(@item) },
    "admin-shop-item-edit" => -> { edit_admin_shop_item_path(@item) },
    "admin-shop-orders" => -> { admin_shop_orders_path }
  }.freeze

  test "every public page paints" do
    walk(PUBLIC, "public")
  end

  test "every participant page paints" do
    sign_in_as(@maker)
    walk(PARTICIPANT, "maker")
  end

  test "every staff page paints" do
    sign_in_as(@admin)
    walk(STAFF, "admin")
  end

  test "the onboarding stage paints" do
    newcomer = create_newcomer(name: nil, email: "newcomer@example.com")
    sign_in_as(newcomer)
    visit onboarding_path(step: Onboarding::STEPS.first)

    assert_selector ".scene__box.plate"
    snap "onboarding-scene"
  end

  private

  def walk(pages, who)
    pages.each do |name, path|
      visit instance_exec(&path)

      assert_no_selector ".exception", visible: :all
      assert_selector "h1, .headline, .plate", minimum: 1
      snap "#{who}-#{name}"
    end
  end

  def snap(name)
    settle_the_screen
    path = Rails.root.join("tmp/screenshots/pages/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.save_screenshot(path)
  end
end
