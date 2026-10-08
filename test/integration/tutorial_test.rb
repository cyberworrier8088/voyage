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

  test "a newcomer is given a practice project, ships it, and claims the free stickers" do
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
    assert_redirected_to shop_item_path(@stickers)
    follow_redirect!

    assert_select "h1", @stickers.name
    assert_select "form[action=?]", shop_orders_path
    save_page("tutorial_sticker_item")

    post shop_orders_path, params: { item_id: @stickers.id, region: "usa", quantity: 1, address_confirm: "1" }

    order = ShopOrder.last
    assert_equal @stickers, order.shop_item
    assert_equal 0, order.total_coins
    assert_redirected_to overview_path
    assert Notification.exists?(user: @user, kind: :delivery, subject: order)

    get shop_path(region: "usa")

    assert_select "a[href^=?]", shop_item_path(@stickers), count: 0

    get shop_item_path(@stickers, region: "usa")

    assert_response :not_found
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
    assert_select "a", text: "Claim stickers", count: 0
    assert_select ".tutorial-note", text: /on the way/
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

  test "the home page and shop reel never list the sticker pack" do
    get root_path

    assert_select ".landing-reel__card", text: /sticker pack/i, count: 0
  end
end
