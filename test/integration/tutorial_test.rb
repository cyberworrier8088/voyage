# frozen_string_literal: true

require "test_helper"

class TutorialTest < ActionDispatch::IntegrationTest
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
    assert_select ".tutorial-note", text: /practice project/
    assert_select ".gate", count: 0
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
    assert_select "[data-tour-steps-value*=?]", "sidebar__link--shop"
    assert_select "a.sidebar__link--shop[href=?]", shop_path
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

    get shop_path(region: "usa")

    assert_select ".tutorial-stickers", count: 0
    assert_select "a[href^=?]", shop_item_path(@stickers), count: 0

    get shop_item_path(@stickers, region: "usa")

    assert_response :not_found
  end

  test "skipping the tutorial stickers spends the coins anyway" do
    project = create_tutorial_project(@user)

    assert_difference -> { @user.reload.spendable_coins }, -ShopItem::TUTORIAL_PRICE do
      post skip_tutorial_stickers_shop_path
    end
    assert_redirected_to overview_path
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

  test "the practice project cannot be deleted and never counts as a shipped project" do
    project = create_tutorial_project(@user, finished: false)

    delete project_path(project)

    assert_not project.reload.deleted?
    assert_not @user.projects.real.exists?
  end

  test "somebody with a real project is not given the tutorial" do
    create_project(user: @user)

    get new_project_path

    assert_select "h1", "New project"
    assert_select ".tutorial-note", count: 0
    assert_select "#project_repo_url"
  end

  test "the home page and shop reel never list the tutorial stickers" do
    get root_path

    assert_select ".landing-reel__card", text: /tutorial stickers/i, count: 0
  end
end
