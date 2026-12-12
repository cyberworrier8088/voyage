# frozen_string_literal: true

require "test_helper"

class TutorialTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  setup do
    @user = create_user(name: "Cornifer", tour_seen_at: nil, address_line_1: "1 Crossroads Way", country: "US")
    @stickers = create_tutorial_reward
    sign_in_as(@user)
  end

  def save_page(name)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/#{name}.html"), response.body)
  end

  test "a newcomer is given a practice project, ships it, and buys the tutorial stickers" do
    get new_project_path

    assert_response :success
    assert_select "h1", "Tutorial"
    assert_select ".tutorial-note", text: /after the tutorial/
    assert_select "#idea-step", count: 0
    assert_select "#project_repo_url", count: 0
    assert_select "#project_demo_url", count: 0
    assert_select "#project_screenshot", count: 0
    assert_select "#project_title[value=?]", "Practice project"

    post projects_path, params: { project: { title: "Practice project", description: "Just the tutorial." } }

    project = Project.last
    assert project.tutorial?
    assert project.screenshot.attached?
    assert_redirected_to project
    follow_redirect!

    assert_select "form[action=?] button", ship_project_path(project), text: "Ship"
    assert_select ".project-devlogs", count: 0
    save_page("tutorial_project")

    assert_difference -> { @user.reload.coins }, LedgerEntry::COIN_VALUES.fetch("onboarding_completed") do
      post ship_project_path(project)
    end

    assert project.reload.approved?
    assert_equal 1, LedgerEntry.where(user: @user, kind: :onboarding_completed).count
    assert_redirected_to project
    follow_redirect!

    assert_select ".tutorial-note a[href=?]", shop_path, text: "Go to shop"
    assert_select "[data-tour-steps-value*=?]", "dock__item--shop"
    assert_select "a.dock__item--shop[href=?]", shop_path
    save_page("tutorial_project_shipped")

    get shop_path(region: "usa")

    assert_select ".tutorial-stickers a[href=?]", shop_item_path(@stickers, region: "usa"), text: "Buy stickers"
    assert_select ".tutorial-stickers form[action=?]", skip_tutorial_stickers_shop_path
    assert_select "[data-tour-steps-value*=?]", "tutorial-stickers"
    save_page("tutorial_shop")

    get shop_item_path(@stickers, region: "usa")

    assert_select "h1", @stickers.name
    assert_select "form[action=?]", shop_orders_path
    assert_select "#quantity[max=?]", "1"

    assert_difference -> { @user.reload.spendable_coins }, -ShopItem::TUTORIAL_PRICE do
      post shop_orders_path, params: { item_id: @stickers.id, region: "usa", quantity: 1, address_confirm: "1" }
    end

    order = ShopOrder.last
    assert_equal @stickers, order.shop_item
    assert_equal ShopItem::TUTORIAL_PRICE, order.total_coins
    assert_redirected_to overview_path
    assert Notification.exists?(user: @user, kind: :delivery, subject: order)
    assert_not_nil @user.reload.tour_seen_at

    get shop_path(region: "usa")

    assert_select ".tutorial-stickers", count: 0
    assert_select "a[href^=?]", shop_item_path(@stickers), count: 0

    get shop_item_path(@stickers, region: "usa")

    assert_response :not_found
  end

  test "the tutorial stickers' skip button asks before it spends the coins" do
    create_tutorial_project(@user)

    get shop_path(region: "usa")

    assert_select "form[action=?][data-turbo-confirm]", skip_tutorial_stickers_shop_path
  end

  test "skipping the tutorial stickers spends the coins anyway" do
    project = create_tutorial_project(@user)

    assert_difference -> { @user.reload.spendable_coins }, -ShopItem::TUTORIAL_PRICE do
      post skip_tutorial_stickers_shop_path
    end
    assert_redirected_to overview_path
    assert_not_nil @user.reload.tour_seen_at
    assert_equal ShopItem::TUTORIAL_PRICE, @user.coins

    post skip_tutorial_stickers_shop_path
    assert_equal ShopItem::TUTORIAL_PRICE, @user.reload.spent_coins

    post shop_orders_path, params: { item_id: @stickers.id, region: "usa", quantity: 1, address_confirm: "1" }
    assert_response :not_found

    get project_path(project)
    assert_select ".tutorial-note", text: /real project/
    assert_select "[data-tour-steps-value]", count: 0
  end

  test "finishing the tutorial twice pays nothing and the stickers are one per person" do
    project = create_tutorial_project(@user)

    assert_no_difference -> { @user.reload.coins } do
      post ship_project_path(project)
    end
    assert_redirected_to project

    post shop_orders_path, params: { item_id: @stickers.id, region: "usa", quantity: 1, address_confirm: "1" }
    assert_equal 1, ShopOrder.where(user: @user, shop_item: @stickers).count

    post shop_orders_path, params: { item_id: @stickers.id, region: "usa", quantity: 1, address_confirm: "1" }

    assert_equal 1, ShopOrder.where(user: @user, shop_item: @stickers).count
    assert_response :not_found

    get project_path(project)
    assert_select "a", text: "Go to shop", count: 0
    assert_select ".tutorial-note", text: /real project/
  end

  test "refunding or rejecting the tutorial stickers keeps their coins spent" do
    admin = create_user(admin: true, name: "Elderbug")
    buyers = { refund: @user, reject: create_user(name: "Quirrel", address_line_1: "2 Crossroads Way", country: "US") }

    buyers.each do |action, buyer|
      create_tutorial_project(buyer)
      sign_in_as buyer
      post shop_orders_path, params: { item_id: @stickers.id, region: "usa", quantity: 1, address_confirm: "1" }
      order = buyer.shop_orders.sole
      spendable = buyer.reload.spendable_coins

      sign_in_as admin
      already = enqueued_jobs.size
      post action == :refund ? refund_fulfilment_order_path(order) : reject_fulfilment_order_path(order),
           params: { shop_order: { external_note: "Lost in the post." } }
      assert order.reload.status.in?(ShopOrder::RETURNED_STATUSES)
      dm = enqueued_jobs.drop(already).find { |job| job["job_class"] == "SlackDmJob" }["arguments"].first["text"]
      assert_includes dm, "Lost in the post."
      assert_no_match(/balance|coins are back/i, dm)

      buyer.reload
      assert_equal spendable, buyer.spendable_coins
      assert_equal spendable, User.with_spendable_coins.find(buyer.id).selected_spendable_coins
      assert_equal spendable, Airtable::UserRow::Lookup.new([ buyer ]).coins(buyer)

      sign_in_as buyer
      get shop_path(region: "usa")
      assert_select ".tutorial-stickers", count: 0
      save_page("tutorial_stickers_#{action}_shop")
      post shop_orders_path, params: { item_id: @stickers.id, region: "usa", quantity: 1, address_confirm: "1" }
      assert_response :not_found
      assert_equal 1, buyer.shop_orders.count
    end
  end

  test "the practice project cannot be deleted and never counts as a shipped project" do
    project = create_tutorial_project(@user, finished: false)

    delete project_path(project)

    assert_not project.reload.deleted?
    assert_not @user.projects.real.exists?
  end
end
