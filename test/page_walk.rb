# frozen_string_literal: true

module PageWalk
  PUBLIC = {
    "landing" => -> { root_path },
    "profile-public" => -> { profile_path("cornifer") },
    "project-public" => -> { project_path(@shipped) },
    "docs-public" => -> { docs_path }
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
    "map-region" => -> { map_region_path(@campaign.region_id) },
    "profile-settings" => -> { settings_path(tab: "profile") },
    "settings" => -> { settings_path },
    "profile-own" => -> { profile_path("cornifer") },
    "projects-rows" => -> { projects_path(view: "list") },
    "shop-rows" => -> { shop_path(view: "list") },
    "docs" => -> { docs_path },
    "doc" => -> { doc_path(@doc) },
    "feed" => -> { feed_path },
    "feed-popular" => -> { popular_feed_path },
    "feed-for-you" => -> { for_you_feed_path },
    "feed-projects" => -> { projects_feed_path },
    "circuit" => -> { overview_path(book: "circuit") }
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
    "admin-announcements" => -> { admin_announcements_path },
    "admin-announcement-edit" => -> { edit_admin_announcement_path(Announcement.sole) },
    "admin-campaigns" => -> { admin_campaigns_path },
    "admin-campaign" => -> { admin_campaign_path(@campaign) },
    "admin-campaign-edit" => -> { edit_admin_campaign_path(@campaign) },
    "admin-shop-items" => -> { admin_shop_items_path },
    "admin-shop-item" => -> { admin_shop_item_path(@item) },
    "admin-shop-item-edit" => -> { edit_admin_shop_item_path(@item) },
    "admin-shop-orders" => -> { admin_shop_orders_path },
    "admin-docs" => -> { admin_docs_path },
    "admin-doc-new" => -> { new_admin_doc_path },
    "admin-doc-edit" => -> { edit_admin_doc_path(@doc) },
    "review-queue-gallery" => -> { review_root_path(view: "gallery") },
    "fulfilment-gallery" => -> { fulfilment_root_path(view: "gallery") },
    "admin-users-gallery" => -> { admin_users_path(view: "gallery") },
    "admin-projects-rows" => -> { admin_projects_path(view: "list") },
    "admin-shop-items-gallery" => -> { admin_shop_items_path(view: "gallery") },
    "admin-circuits" => -> { admin_circuits_path }
  }.freeze

  def forget_list_view
    page.driver.browser.manage.delete_cookie("list_view")
  rescue Selenium::WebDriver::Error::NoSuchCookieError
    nil
  end

  def build_world
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1),
                            program_ends_on: 6.weeks.from_now.to_date)
    @admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                         slack_id: "U0GATEKEEPER", username: "quirrel", role: :super_admin)
    Announcement.create!(title: "Round two is open", body: "Bring something finished.", published: true,
                         created_by: @admin)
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
    @doc = Doc.create!(title: "Shipping a project", heading: "Getting started", published: true,
                       public_access: true, updated_by: @admin,
                       body: "# Shipping a project\n\nA ship is a finished thing someone else can run.\n\n" \
                             "## What to include\n\n- A screenshot of it running\n- A link to the code\n" \
                             "- A devlog or two\n\n> Reviewers read the devlogs first.")
    Doc.create!(title: "Reading a devlog", heading: "Reviewing", published: true, audience: :reviewers,
                body: "Look for the running thing before the code.")
  rescue StandardError => e
    raise "the page walk's world could not be built: #{e.class}: #{e.message}"
  end
end
