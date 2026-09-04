# frozen_string_literal: true

require "test_helper"

class AdminPaletteTest < ActionDispatch::IntegrationTest
  setup do
    @admin = create_user(admin: true)
  end

  def create_order(user)
    item = ShopItem.create!(name: "Trail cap", status: :hidden)
    ShopOrder.create!(user: user, shop_item: item, item_name: item.name,
                      quantity: 1, status: :placed, region: "usa",
                      unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
  end

  test "hidden from participants and reviewers" do
    sign_in_as(create_user)
    get admin_palette_path(q: "x")
    assert_response :not_found

    sign_in_as(create_reviewer)
    get admin_palette_path(q: "x")
    assert_response :not_found
  end

  test "a numeric query finds records by id" do
    user = create_user(username: "bramric", name: "Bram")
    project = create_project(user: user, title: "Lantern")
    order = create_order(user)
    sign_in_as(@admin)

    get admin_palette_path(q: user.id.to_s)
    assert_response :success
    assert_select "a[href=?]", edit_admin_user_path(user)

    get admin_palette_path(q: project.id.to_s)
    assert_select "a[href=?]", admin_project_path(project)

    get admin_palette_path(q: order.id.to_s)
    assert_select "a[href=?]", fulfilment_order_path(order)
  end

  test "a slack id hits the exact branch" do
    user = create_user(slack_id: "U0AB12CD34")
    sign_in_as(@admin)

    get admin_palette_path(q: "U0AB12CD34")
    assert_select "a[href=?]", edit_admin_user_path(user)
  end

  test "text matches username, title and item name, capped at five" do
    user = create_user(username: "cornifer", name: "Cornifer")
    project = create_project(user: user, title: "Cornifer maps")
    order = create_order(user)
    3.times { |i| create_user(username: "corn#{i}", name: "Corn #{i}") }
    sign_in_as(@admin)

    get admin_palette_path(q: "corn")
    assert_response :success
    assert_select "a[href=?]", edit_admin_user_path(user)
    assert_select "a[href=?]", admin_project_path(project)
    assert_select ".palette__row", 5 # 4 users + 1 project

    get admin_palette_path(q: "Trail cap")
    assert_select "a[href=?]", fulfilment_order_path(order)
  end

  test "a soft-deleted project is still findable" do
    project = create_project(title: "Ghost ship")
    project.update!(deleted_at: Time.current)
    sign_in_as(@admin)

    get admin_palette_path(q: "Ghost")
    assert_select "a[href=?]", admin_project_path(project)
    assert_select ".palette__context", text: /deleted/
  end

  test "a short non-numeric query returns the empty state" do
    sign_in_as(@admin)

    get admin_palette_path(q: "a")
    assert_select ".palette__empty"
    assert_select ".palette__row", 0
  end

  test "the palette mounts only for admins" do
    sign_in_as(@admin)
    get overview_path
    assert_select "[data-controller=palette]", 1

    sign_in_as(create_user)
    get overview_path
    assert_select "[data-controller=palette]", 0
  end
end
